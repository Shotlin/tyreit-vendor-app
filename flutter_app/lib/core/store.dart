import 'dart:async';
import 'dart:convert';
import 'alert_words.dart';
import 'phone.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/api.dart';
import '../data/models.dart';
import 'i18n.dart';

late Store store;

/// Something that needs the partner now: a new order, a stock question, or a
/// change to see.
class Alert {
  final PartnerOrder? order;

  /// Set for a change, cancellation or return request.
  final PartnerEvent? event;
  const Alert({this.order, this.event});
  String get key => event?.id ?? '${order!.id}:${order!.status.name}';
}

/// The app's memory: who is signed in, the last copy of the server's data, and
/// stock changes still waiting for the internet.
class Store extends ChangeNotifier {
  static const _k = 'tyreit.partner.app.v2';
  final PartnerApi api;
  final DateTime Function() now;
  Store(this.api, {DateTime Function()? clock}) : now = clock ?? DateTime.now {
    api.events.listen((_) => refresh());
  }

  Snapshot? data;
  bool signedIn = false, chosenLanguage = false, sawGuide = false, sound = true;
  bool offline = false;

  /// The server cannot answer just now, though the phone has internet.
  bool trouble = false;

  /// A queued change was tried and could not be sent yet.
  bool stuck = false;

  /// Stock changes not yet accepted by the server, oldest first.
  List<Map<String, Object?>> queue = [];

  /// The shop that made the queued changes.
  String? queueOwner;

  /// Changes the server would not take, shown until the vendor has seen them:
  /// {'tyre': name} for one tyre, {'lost': count} for another sign-in's.
  List<Map<String, Object?>> refused = [];

  /// Alerts the partner has silenced; the job stays on Today.
  final silenced = <String>{};
  final _keys = <String, String>{};
  Future<void>? _running;
  bool _again = false;
  Timer? _poll;
  bool _gone = false;

  /// Keep the screen on while the app is open, for a phone at the counter.
  bool awake = false;

  /// This phone's address for alerts, once the server has it.
  String? _device;

  /// What the server last said and what is on screen, to leave both alone when
  /// there is no news.
  Snapshot? _heard, _shown;

  Future<void> load() async {
    final s = (await SharedPreferences.getInstance()).getString(_k);
    if (s != null) {
      try {
        final j = (jsonDecode(s) as Map).cast<String, Object?>();
        lang = j['lang'] as String;
        signedIn = j['in'] as bool;
        chosenLanguage = j['chosen'] as bool;
        sawGuide = j['guide'] as bool;
        sound = j['sound'] as bool;
        awake = j['awake'] as bool? ?? false;
        queue = [for (final q in j['queue'] as List) (q as Map).cast<String, Object?>()];
        queueOwner = j['owner'] as String?;
        refused = [for (final r in j['refused'] as List? ?? const []) (r as Map).cast<String, Object?>()];
        if (j['data'] != null) data = Snapshot.fromJson((j['data'] as Map).cast());
      } catch (_) {/* a broken save starts fresh */}
    }
    if (signedIn) await refresh();
  }

  Future<void> save() async => (await SharedPreferences.getInstance())
      .setString(_k, jsonEncode({'lang': lang, 'in': signedIn, 'chosen': chosenLanguage, 'guide': sawGuide, 'sound': sound, 'awake': awake, 'queue': queue, 'owner': queueOwner, 'refused': refused, 'data': data?.toJson()}));

  void _changed() {
    save();
    notifyListeners();
  }

  /// Asks for news while the app is open, as often as the server says.
  void watch() {
    if (_gone) return;
    _poll ??= Timer(api.pollEvery, () async {
      if (signedIn) await refresh();
      _poll = null;
      watch();
    });
  }

  @override
  void dispose() {
    _gone = true;
    _poll?.cancel();
    super.dispose();
  }

  /// One refresh at a time; a call made while one runs is followed by another,
  /// so what it returns is never older than the call.
  Future<void> refresh() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = () async {
      do {
        _again = false;
        await _refreshOnce();
      } while (_again);
    }()
        .whenComplete(() => _running = null);
  }

  Future<void> _refreshOnce() async {
    if (!signedIn) return;
    try {
      if (data != null) await _flush();
      var fresh = await api.fetch();
      if (!signedIn) return;
      if (data == null && queue.isNotEmpty) {
        // Signed in again: kept changes go only to the shop that made them.
        if (fresh.partner.id == queueOwner) {
          data = fresh;
          await _flush();
          fresh = await api.fetch();
          if (!signedIn) return;
        } else {
          refused.add({'lost': queue.length});
          queue = [];
        }
      }
      final same = identical(fresh, _heard) && identical(data, _shown) && queue.isEmpty && !offline && !trouble && !stuck;
      _heard = fresh;
      if (same) return; // nothing to save or draw again
      data = fresh;
      for (final q in queue) {
        _apply(q);
      }
      _shown = data;
      offline = trouble = false;
    } on ApiException catch (e) {
      if (e.code == ApiCode.unauthenticated) return signOut(expired: true);
      offline = e.code == ApiCode.offline;
      trouble = !offline && e.code.temporary;
    } catch (error, stack) {
      // An answer the app cannot read must not freeze the screen.
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
    }
    _changed();
  }

  void setLanguage(String l) {
    lang = l;
    chosenLanguage = true;
    _changed();
    phone.call('words', alertWords());
  }

  void seenGuide() {
    sawGuide = true;
    _changed();
  }

  void setSound(bool on) {
    sound = on;
    _changed();
  }

  void silence(String key) {
    silenced.add(key);
    notifyListeners();
  }

  void unsilence(String key) {
    silenced.remove(key);
    notifyListeners();
  }

  Future<void> signIn(String requestId, String code) async {
    await api.verifyCode(requestId, code, lang: lang);
    signedIn = true;
    await refresh();
    linkPhone();
  }

  /// Gives the phone its words, reads what it allows, and tells the server where to ring.
  Future<void> linkPhone() async {
    if (!phone.android) return;
    await phone.call('words', alertWords());
    await phone.call('awake', awake);
    await phone.check();
    if (!signedIn) return;
    final token = await phone.call<String>('token');
    if (token == null) return;
    try {
      phone.delivery.value = await api.registerDevice(token, model: phone.status.value?.model);
      _device = token;
    } on ApiException {
      // Tried again when the app next comes to the front.
    }
  }

  void keepAwake(bool on) {
    awake = on;
    phone.call('awake', on);
    _changed();
  }

  /// [expired] is the server ending the session: changes not yet sent are kept
  /// for the next sign-in of the same shop.
  void signOut({bool expired = false}) {
    if (signedIn) {
      final device = _device;
      if (device == null || expired) {
        api.logout();
      } else {
        // While the session still works, so this phone stops ringing for the shop.
        api.removeDevice(device).catchError((Object _) {}).whenComplete(api.logout);
      }
      _device = null;
      phone.call('forget');
    }
    signedIn = false;
    data = null;
    if (!expired) {
      queue = [];
      refused = [];
      queueOwner = null;
    }
    offline = trouble = stuck = false;
    silenced.clear();
    _keys.clear();
    _changed();
  }

  PartnerProfile get partner => data!.partner;
  List<StockItem> get stock => data?.stock ?? const [];
  List<PartnerOrder> get orders => data?.orders ?? const [];
  StockItem item(String offerId) => stock.firstWhere((s) => s.offerId == offerId);
  StockItem? bySku(String sku) => stock.where((s) => s.sku == sku).firstOrNull;
  PartnerOrder? order(String id) => orders.where((o) => o.id == id).firstOrNull;

  /// New paid orders and stock questions, the most urgent first.
  List<PartnerOrder> get waiting {
    final list = orders.where((o) => o.status == PartStatus.placed || o.status == PartStatus.awaitingConfirmation).toList();
    list.sort((a, b) => (a.acceptBy ?? a.createdAt).compareTo(b.acceptBy ?? b.createdAt));
    return list;
  }

  /// Changes not yet seen, oldest first.
  List<PartnerEvent> get unseen => (data?.events ?? const <PartnerEvent>[]).where((e) => e.unseen).toList();

  PartnerEvent? unseenFor(String partId) => unseen.where((e) => e.partId == partId).lastOrNull;

  /// The return or replacement this order is waiting on: an old tyre to take back.
  ChangeRequest? returnFor(String partId) => (data?.changes ?? const <ChangeRequest>[]).where((c) => c.partId == partId && c.waiting).firstOrNull;

  /// What should ring right now: a changed order first, so nothing wrong is sent.
  Alert? get alerting => [for (final e in unseen) Alert(event: e, order: order(e.partId ?? '')), for (final o in waiting) Alert(order: o)].where((a) => !silenced.contains(a.key)).firstOrNull;

  void seenRefused() {
    refused = [];
    _changed();
  }

  /// Order actions need the server's yes. A retry of the same action reuses its
  /// key, so a lost reply can never do it twice. Returns null when it worked.
  Future<ApiCode?> send(String action, Future<void> Function(String key) call) async {
    final key = _keys.putIfAbsent(action, uuid);
    try {
      await call(key);
    } on ApiException catch (e) {
      // Not a no: the key is kept, so trying again is the same request.
      if (e.code.temporary) {
        if (e.code == ApiCode.offline) offline = true;
        notifyListeners();
        return e.code;
      }
      _keys.remove(action);
      await refresh();
      return e.code;
    }
    _keys.remove(action);
    await refresh();
    return null;
  }

  // Stock changes are safe to keep on the phone and send later.

  // The partner thinks in what is free to sell; the server holds the whole shelf.

  /// A tap on - or +: so many tyres sold or received, on top of whatever the
  /// count is by the time it arrives.
  void setFree(String offerId, int free) {
    final delta = free - item(offerId).free;
    if (delta != 0) _adjust(offerId, delta, 0, delta < 0 ? 'counter_sale' : 'received');
  }

  /// A full count of the shelf. The server refuses it if the count changed
  /// meanwhile, and the vendor is asked to count again.
  void countFree(String offerId, int free) {
    final s = item(offerId);
    queue.removeWhere((q) => q['op'] == 'stock' && q['offerId'] == offerId && q['sent'] != true);
    _enqueue({'op': 'stock', 'offerId': offerId, 'onHand': free + s.reserved, 'version': s.version});
  }

  void markDamaged(String offerId, int qty) => _adjust(offerId, -qty, qty, 'damaged');

  void _adjust(String offerId, int delta, int damaged, String reason) {
    // Taps not yet tried are added together, so a slip and its correction cancel
    // out. One already tried keeps its key and its numbers, or the server could
    // not tell a repeat from a new change.
    final last = queue.where((q) => q['offerId'] == offerId).lastOrNull;
    if (last != null && last['op'] == 'adjust' && last['sent'] != true && (last['reason'] == 'damaged') == (reason == 'damaged')) {
      final sum = (last['delta'] as int) + delta;
      last['delta'] = sum;
      last['damagedDelta'] = (last['damagedDelta'] as int) + damaged;
      if (reason != 'damaged') last['reason'] = sum < 0 ? 'counter_sale' : 'received';
      if (sum == 0 && last['damagedDelta'] == 0) queue.remove(last);
      _apply({'op': 'adjust', 'offerId': offerId, 'delta': delta, 'damagedDelta': damaged});
      _changed();
      refresh();
      return;
    }
    _enqueue({'op': 'adjust', 'offerId': offerId, 'delta': delta, 'damagedDelta': damaged, 'reason': reason, 'key': uuid()});
  }

  bool get helper => api.helper;

  /// Tyres sold at the counter, kept on the phone until the server has them.
  void sell(Map<String, int> items) => _enqueue({'op': 'sale', 'items': items, 'key': uuid()});

  void confirmStock(String offerId) => _enqueue({'op': 'confirm', 'offerId': offerId});

  /// New free counts by SKU, from a filled stock sheet.
  void setMany(Map<String, int> freeBySku) => _enqueue({
        'op': 'bulk',
        'rows': {for (final e in freeBySku.entries) e.key: e.value + (bySku(e.key)?.reserved ?? 0)},
        'versions': {for (final sku in freeBySku.keys) if (bySku(sku) != null) sku: bySku(sku)!.version},
      });

  void _enqueue(Map<String, Object?> op) {
    queueOwner = data?.partner.id ?? queueOwner;
    queue.add(op);
    _apply(op);
    _changed();
    refresh();
  }

  /// Shows a queued change at once, before the server has it.
  void _apply(Map<String, Object?> q) {
    final d = data;
    if (d == null) return;
    StockItem edit(StockItem s) {
      if (q['op'] == 'sale') {
        final sold = (q['items'] as Map)[s.offerId] as int?;
        return sold == null ? s : s.copy(onHand: s.onHand > sold ? s.onHand - sold : 0, stockUpdatedAt: now(), stale: false);
      }
      final rows = q['op'] == 'bulk' ? q['rows'] as Map : null;
      if (rows != null) return rows.containsKey(s.sku) ? s.copy(onHand: rows[s.sku] as int, stockUpdatedAt: now(), stale: false) : s;
      if (q['offerId'] != s.offerId) return s;
      if (q['op'] == 'adjust') {
        final onHand = s.onHand + (q['delta'] as int);
        return s.copy(onHand: onHand < 0 ? 0 : onHand, damaged: s.damaged + (q['damagedDelta'] as int), stockUpdatedAt: now(), stale: false);
      }
      return s.copy(onHand: q['onHand'] as int?, damaged: q['damaged'] as int?, stockUpdatedAt: now(), stale: false);
    }

    data = d.copy(stock: [for (final s in d.stock) edit(s)]);
  }

  /// Sends queued changes in order. A change leaves the queue only once the
  /// server has it, or has refused it and the vendor is told.
  Future<void> _flush() async {
    while (queue.isNotEmpty) {
      final q = queue.first;
      if (q['sent'] != true) {
        q['sent'] = true;
        await save(); // before it leaves, so a restart cannot change what this key means
      }
      try {
        switch (q['op']) {
          case 'adjust':
            _moved(q['offerId'] as String,
                await api.adjustStock(q['key'] as String, q['offerId'] as String, delta: q['delta'] as int, damagedDelta: q['damagedDelta'] as int, reason: q['reason'] as String));
          case 'stock':
            _moved(q['offerId'] as String, await api.updateStock(q['offerId'] as String, onHand: q['onHand'] as int?, damaged: q['damaged'] as int?, version: q['version'] as int?));
          case 'confirm':
            await api.confirmStock(q['offerId'] as String);
          case 'sale':
            final items = (q['items'] as Map).cast<String, int>();
            await api.sell(q['key'] as String, items);
            for (final id in items.keys) {
              _moved(id, (stock.where((s) => s.offerId == id).firstOrNull?.version ?? -1) + 1);
            }
          default:
            final result = await api.bulkStock((q['rows'] as Map).cast(), versions: (q['versions'] as Map?)?.cast() ?? const {});
            for (final sku in result.unknownSkus) {
              _refuse(_tyreName(bySku(sku)) ?? sku);
            }
        }
      } on ApiException catch (e) {
        if (e.code == ApiCode.offline || e.code == ApiCode.unauthenticated) rethrow;
        if (e.code.temporary) {
          stuck = true; // kept, and tried again on the next refresh
          return;
        }
        if (q['items'] case final Map sold) {
          for (final id in sold.keys) {
            _refuse(_tyreName(stock.where((s) => s.offerId == id).firstOrNull) ?? '$id');
          }
        } else if (q['rows'] case final Map rows) {
          for (final sku in rows.keys) {
            _refuse(_tyreName(bySku('$sku')) ?? '$sku');
          }
        } else {
          _refuse(_tyreName(stock.where((s) => s.offerId == q['offerId']).firstOrNull) ?? '${q['offerId']}');
        }
      }
      queue.remove(q);
    }
    stuck = false;
  }

  /// Our own change moved the version on: later counts made on the old one are
  /// still good. A jump of more than one means someone else changed it too.
  void _moved(String offerId, int? version) {
    if (version == null) return;
    for (final q in queue) {
      if (q['op'] == 'stock' && q['offerId'] == offerId && q['version'] == version - 1) q['version'] = version;
    }
    final d = data;
    if (d != null) data = d.copy(stock: [for (final s in d.stock) s.offerId == offerId ? s.copy(version: version) : s]);
  }

  String? _tyreName(StockItem? s) => s == null ? null : '${s.name} ${s.size}';

  void _refuse(String tyre) {
    if (!refused.any((r) => r['tyre'] == tyre)) refused.add({'tyre': tyre});
  }
}
