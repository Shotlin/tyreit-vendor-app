import 'dart:async';
import 'dart:convert';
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

  /// Stock changes not yet accepted by the server, oldest first.
  List<Map<String, Object?>> queue = [];

  /// Alerts the partner has silenced; the job stays on Today.
  final silenced = <String>{};
  final _keys = <String, String>{};
  Future<void>? _running;
  bool _again = false;
  Timer? _poll;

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
        queue = [for (final q in j['queue'] as List) (q as Map).cast<String, Object?>()];
        if (j['data'] != null) data = Snapshot.fromJson((j['data'] as Map).cast());
      } catch (_) {/* a broken save starts fresh */}
    }
    if (signedIn) await refresh();
  }

  Future<void> save() async => (await SharedPreferences.getInstance())
      .setString(_k, jsonEncode({'lang': lang, 'in': signedIn, 'chosen': chosenLanguage, 'guide': sawGuide, 'sound': sound, 'queue': queue, 'data': data?.toJson()}));

  void _changed() {
    save();
    notifyListeners();
  }

  /// Checks for news every 20 seconds while the app is open.
  void watch() => _poll ??= Timer.periodic(const Duration(seconds: 20), (_) {
        if (signedIn) refresh();
      });

  @override
  void dispose() {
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
      await _flush();
      final fresh = await api.fetch();
      if (!signedIn) return;
      data = fresh;
      for (final q in queue) {
        _apply(q);
      }
      offline = false;
    } on ApiException catch (e) {
      if (e.code == ApiCode.offline) offline = true;
      if (e.code == ApiCode.unauthenticated) return signOut();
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
  }

  void signOut() {
    if (signedIn) api.logout();
    signedIn = false;
    data = null;
    queue = [];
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

  /// Order actions need the server's yes. A retry of the same action reuses its
  /// key, so a lost reply can never do it twice. Returns null when it worked.
  Future<ApiCode?> send(String action, Future<void> Function(String key) call) async {
    final key = _keys.putIfAbsent(action, uuid);
    try {
      await call(key);
    } on ApiException catch (e) {
      if (e.code == ApiCode.offline) {
        offline = true;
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

  /// The partner counts what is free to sell; the server holds the whole shelf.
  void setFree(String offerId, int free) {
    queue.removeWhere((q) => q['op'] == 'stock' && q['offerId'] == offerId && q['damaged'] == null);
    _enqueue({'op': 'stock', 'offerId': offerId, 'onHand': free + item(offerId).reserved});
  }

  void markDamaged(String offerId, int qty) {
    final s = item(offerId);
    _enqueue({'op': 'stock', 'offerId': offerId, 'onHand': s.onHand - qty, 'damaged': s.damaged + qty});
  }

  void confirmStock(String offerId) => _enqueue({'op': 'confirm', 'offerId': offerId});

  /// New free counts by SKU, from a filled stock sheet.
  void setMany(Map<String, int> freeBySku) => _enqueue({
        'op': 'bulk',
        'rows': {for (final e in freeBySku.entries) e.key: e.value + (bySku(e.key)?.reserved ?? 0)}
      });

  void _enqueue(Map<String, Object?> op) {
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
      final rows = q['op'] == 'bulk' ? q['rows'] as Map : null;
      if (rows != null) return rows.containsKey(s.sku) ? s.copy(onHand: rows[s.sku] as int, stockUpdatedAt: now(), stale: false) : s;
      if (q['offerId'] != s.offerId) return s;
      return s.copy(onHand: q['onHand'] as int?, damaged: q['damaged'] as int?, stockUpdatedAt: now(), stale: false);
    }

    data = d.copy(stock: [for (final s in d.stock) edit(s)]);
  }

  Future<void> _flush() async {
    while (queue.isNotEmpty) {
      final q = queue.first;
      try {
        await switch (q['op']) {
          'stock' => api.updateStock(q['offerId'] as String, onHand: q['onHand'] as int?, damaged: q['damaged'] as int?),
          'confirm' => api.confirmStock(q['offerId'] as String),
          _ => api.bulkStock((q['rows'] as Map).cast()),
        };
      } on ApiException catch (e) {
        if (e.code == ApiCode.offline || e.code == ApiCode.unauthenticated) rethrow;
        // The server refused it; dropping it shows the server's truth again.
      }
      queue.remove(q);
    }
  }
}
