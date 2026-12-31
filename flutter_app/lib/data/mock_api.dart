import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'models.dart';
import 'sample.dart';

/// Plays the backend in sample mode, keeping the rules of the contract
/// (`states.md`): stock is held from the moment the customer orders, only a paid
/// order can be accepted, handover needs the customer's code, and the invoice
/// must be for exactly what the customer paid.
class MockApi implements PartnerApi {
  static const _key = 'tyreit.partner.server.v2';

  /// Demo switch for a phone with no internet.
  bool offline = false;
  final Duration delay;
  final DateTime Function() now;
  final bool persist;
  final _events = StreamController<void>.broadcast();
  final _done = <String>{};
  late Snapshot _data;

  /// What only the server knows: the codes people will say, by part id.
  Map<String, String> _codes = {};
  int _next = 2042, _ids = 0;

  MockApi({this.delay = const Duration(milliseconds: 350), DateTime Function()? clock, this.persist = true}) : now = clock ?? DateTime.now {
    reset();
  }

  void reset() {
    final t = now();
    _data = Snapshot(
        partner: samplePartner,
        personName: demoPerson,
        personPhone: demoPhone,
        stock: sampleStock(t),
        orders: sampleOrders(t),
        events: const [],
        settlements: sampleSettlements(t),
        availability: sampleAvailability,
        jobs: sampleJobs(t),
        tickets: const []);
    _codes = {...sampleCodes};
    _next = 2042;
    _done.clear();
    _setup = _noSetup;
    _billed = {};
    _helpers = [];
    _sales = [];
    _barcodes = {};
    _who = null;
    _alerts = const AlertSettings();
    _claims = [];
  }

  BillSetup _setup = _noSetup;

  /// Order part to bill number, for the bills made here.
  Map<String, String> _billed = {};
  static const _noSetup = BillSetup(legalName: 'Gupta Tyre House', address: 'Gwalior Road, near Sipri Bazar, Jhansi 284003', gstin: sampleGstin, stateName: 'Uttar Pradesh');

  @override
  Future<BillSetup> billSetup() async {
    await _net();
    return _setup;
  }

  @override
  Future<BillSetup> saveBillSetup(Map<String, Object?> input) async {
    final gstin = '${input['gstin'] ?? _setup.gstin ?? ''}';
    final signature = input['signatureFileId'] as String? ?? _setup.signatureFileId;
    final prefix = '${input['prefix'] ?? ''}';
    await _do(() {
      _require(validGstin(gstin) && RegExp(r'^[A-Za-z0-9-]{1,4}$').hasMatch(prefix), ApiCode.validation);
      _setup = BillSetup(
          ready: signature != null,
          legalName: _setup.legalName,
          address: input['address'] as String? ?? _setup.address,
          gstin: gstin,
          stateName: _setup.stateName,
          tradeName: input['tradeName'] as String?,
          prefix: prefix,
          nextNumber: '$prefix/26-27/${'${input['startNumber'] ?? 1}'.padLeft(4, '0')}',
          signatureFileId: signature,
          eInvoiceApplies: input['eInvoiceApplies'] == true,
          compositionScheme: input['compositionScheme'] == true);
    });
    return _setup;
  }

  OrderBill _bill(String partId, {String? name, String? address}) {
    final o = _order(partId);
    final number = _billed[partId];
    final buyer = name ?? o.billing?.name ?? '';
    final at = address ?? o.billing?.address;
    final total = o.invoiceAmountPaise;
    bool english(String s) => s.runes.every((r) => r < 128);
    final blockers = <String, String>{
      if (!_setup.ready) 'setup_needed': 'Set up your bill once.',
      if (_setup.compositionScheme) 'composition_scheme': 'Upload your own bill.',
      if (o.status == PartStatus.placed) 'not_ready_for_bill': 'Accept the order first.',
      if (number != null || o.invoiceUploaded) 'already_billed': 'This order has its bill.',
      if ((at ?? '').isEmpty && total >= 5000000) 'buyer_address_needed': "Add the customer's address to the bill.",
      if (!english(buyer) || !english(at ?? '')) 'name_not_printable': "Type the customer's name and address in English letters.",
    };
    return OrderBill(
        issued: number != null,
        number: number,
        url: number == null ? null : 'sample:$partId',
        canIssue: blockers.isEmpty,
        blockers: blockers,
        buyerName: buyer,
        buyerAddress: at,
        buyerGstin: o.billing?.gstin,
        lines: [for (final l in o.lines) BillLine(name: '${l.name} ${l.size}', hsn: '401110', qty: l.qty, ratePercent: 18, totalPaise: l.unitPricePaise * l.qty)],
        gstPaise: total - (total * 100 / 118).round(),
        totalPaise: total);
  }

  @override
  Future<OrderBill> orderBill(String partId) async {
    await _net();
    return _bill(partId);
  }

  Uint8List _pdf(OrderBill b, String title) => samplePdf([
        title,
        'SAMPLE - not a real bill',
        _setup.legalName,
        'GSTIN: ${_setup.gstin}',
        'Bill to: ${b.buyerName}',
        for (final l in b.lines) '${l.qty} x ${l.name}   HSN ${l.hsn}   Rs ${(l.totalPaise / 100).toStringAsFixed(2)}',
        'GST included: Rs ${(b.gstPaise / 100).toStringAsFixed(2)}',
        'Total: Rs ${(b.totalPaise / 100).toStringAsFixed(2)}',
      ]);

  @override
  Future<Uint8List> draftBill(String partId) async {
    await _net();
    return _pdf(_bill(partId), 'DRAFT');
  }

  @override
  Future<void> issueBill(String key, String partId, {String? buyerName, String? buyerAddress}) => _once(key, () {
        final bill = _bill(partId, name: buyerName, address: buyerAddress);
        _require(bill.canIssue);
        final used = _billed.length;
        _billed[partId] = '${_setup.prefix}/26-27/${'${used + 1}'.padLeft(4, '0')}';
        _put(_order(partId).copy(invoiceUploaded: true));
      });

  @override
  Future<Uint8List> billPdf(String url) async {
    await _net();
    final b = _bill(url.substring('sample:'.length));
    return _pdf(b, 'TAX INVOICE ${b.number}');
  }

  Future<void> load() async {
    if (!persist) return;
    final s = (await SharedPreferences.getInstance()).getString(_key);
    if (s == null) return;
    try {
      final j = (jsonDecode(s) as Map).cast<String, Object?>();
      _data = Snapshot.fromJson((j['data'] as Map).cast());
      _codes = (j['codes'] as Map).cast<String, String>();
      _next = j['next'] as int;
      _ids = j['ids'] as int;
      _done.addAll((j['done'] as List).cast());
      _setup = j['setup'] == null ? _noSetup : BillSetup.fromJson((j['setup'] as Map).cast());
      _billed = ((j['billed'] as Map?) ?? const {}).cast<String, String>();
      _helpers = j['helpers'] == null ? [] : jsonList(j['helpers'], Helper.fromJson);
      _sales = jsonList(j['sales'], CounterSale.fromJson);
      _barcodes = ((j['barcodes'] as Map?) ?? const {}).cast<String, String>();
      _who = j['who'] as String?;
      _alerts = j['alerts'] == null ? const AlertSettings() : AlertSettings.fromJson((j['alerts'] as Map).cast());
      _claims = jsonList(j['claims'], Claim.fromJson);
    } catch (_) {
      reset();
    }
  }

  Future<void> _save() async {
    if (!persist) return;
    await (await SharedPreferences.getInstance())
        .setString(_key, jsonEncode({'data': _data.toJson(), 'codes': _codes, 'next': _next, 'ids': _ids, 'done': _done.toList(), 'setup': _setup.toJson(), 'billed': _billed,
          'helpers': [for (final h in _helpers) h.toJson()], 'sales': [for (final s in _sales) s.toJson()], 'barcodes': _barcodes, 'who': _who,
          'alerts': _alerts.toJson(), 'claims': [for (final c in _claims) c.toJson()]}));
  }

  Future<void> _net() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (offline) throw const ApiException(ApiCode.offline);
  }

  /// One change: check the network, run it, save.
  Future<void> _do(void Function() change) async {
    await _net();
    change();
    await _save();
  }

  /// An order action: run once per idempotency key.
  Future<void> _once(String key, void Function() change) async {
    await _net();
    if (_done.contains(key)) return;
    change();
    _done.add(key);
    await _save();
  }

  String _id(String kind) => '$kind-${++_ids}';

  @override
  Stream<void> get events => _events.stream;

  @override
  Future<CodeRequest> requestCode(String phone) async {
    await _net();
    // Like the real server, a number is only refused when the code is checked.
    return CodeRequest(phone, demoCode);
  }

  @override
  Future<void> verifyCode(String requestId, String code, {required String lang}) async {
    await _net();
    if (code != demoCode) throw const ApiException(ApiCode.otpInvalid);
    final helping = _helpers.any((h) => h.phone == requestId);
    if (requestId != demoPhone && !helping) throw const ApiException(ApiCode.notInvited);
    _who = helping ? requestId : null;
    await _save();
  }

  List<Helper> _helpers = [];
  AlertSettings _alerts = const AlertSettings();
  List<Claim> _claims = [];

  @override
  Future<ShopNumbers> numbers() async {
    await _net();
    final low = _data.stock.where((s) => s.free <= 2 && s.status == OfferStatus.active).take(3).toList();
    final best = _data.stock.first;
    return ShopNumbers(sentences: [
      if (low.isNotEmpty)
        Insight('running_out', tone: 'warn', values: {'name': '${low.first.brandName} ${low.first.name}', 'size': low.first.size, 'free': low.first.free, 'daysLeft': low.first.free * 3, 'soldPerWeek': 2}),
      const Insight('answer_time', tone: 'good', values: {'minutes': 4, 'allowed': 15}),
      const Insight('on_time', tone: 'good', values: {'percent': 96, 'orders': 25, 'days': 30}),
      Insight('top_seller', values: {'name': '${best.brandName} ${best.name}', 'size': best.size, 'sold': 14, 'days': 30}),
    ], topSellers: [
      (name: '${best.brandName} ${best.name}', size: best.size, sold: 14),
    ], runningOut: [
      for (final s in low) (name: '${s.brandName} ${s.name}', size: s.size, free: s.free),
    ], missed: const [
      (name: 'CEAT SecuraDrive', size: '205/55 R16', waiting: 2, refused: 0),
    ]);
  }

  @override
  Future<AlertSettings> alertSettings() async {
    await _net();
    _require(!helper, ApiCode.forbidden);
    return _alerts;
  }

  @override
  Future<AlertSettings> saveAlerts(bool whatsapp, String? number) async {
    await _do(() {
      _require(!helper, ApiCode.forbidden);
      _require(!whatsapp || RegExp(r'^\+91\d{10}$').hasMatch(number ?? _alerts.number ?? ''), ApiCode.validation);
      _alerts = AlertSettings(whatsapp: whatsapp, number: number ?? _alerts.number);
    });
    return _alerts;
  }

  @override
  Future<bool> testAlert() async {
    await _net();
    _require(_alerts.whatsapp && _alerts.number != null);
    return true;
  }

  @override
  Future<List<Claim>> claims() async {
    await _net();
    return _claims;
  }

  @override
  Future<String> addClaim(String key, Map<String, Object?> claim) async {
    final number = 'WC-${1001 + _claims.length}';
    await _once(key, () {
      final name = '${claim['tyreName'] ?? ''}'.trim();
      _require(name.length >= 2 && claimDamage.contains(claim['damage']) && (claim['fileIds'] as List).isNotEmpty, ApiCode.validation);
      _claims = [
        Claim(id: _id('claim'), number: number, at: now(), status: 'submitted', tyreName: name, damage: '${claim['damage']}', weekCode: claim['weekCode'] as String?, customerName: claim['customerName'] as String?),
        ..._claims,
      ];
    });
    return number;
  }
  List<CounterSale> _sales = [];
  Map<String, String> _barcodes = {};

  /// The signed-in helper's number; null is the owner.
  String? _who;

  @override
  bool get helper => _who != null;

  @override
  Future<List<Helper>> helpers() async {
    await _net();
    _require(!helper, ApiCode.forbidden);
    return [const Helper(id: 'owner', phone: demoPhone, name: demoPerson, owner: true, you: true), ..._helpers];
  }

  @override
  Future<void> addHelper(String key, String name, String phone) => _once(key, () {
        _require(!helper, ApiCode.forbidden);
        _require(name.trim().isNotEmpty && RegExp(r'^\+91\d{10}$').hasMatch(phone), ApiCode.validation);
        _require(phone != demoPhone && _helpers.every((h) => h.phone != phone), ApiCode.conflict);
        _helpers = [..._helpers, Helper(id: _id('helper'), phone: phone, name: name.trim())];
      });

  @override
  Future<void> removeHelper(String id) => _do(() => _helpers = [for (final h in _helpers) if (h.id != id) h]);

  @override
  Future<void> sell(String key, Map<String, int> items) => _once(key, () {
        _require(items.isNotEmpty && items.entries.every((e) => e.value > 0), ApiCode.validation);
        _require(items.entries.every((e) => _offer(e.key).onHand >= e.value), ApiCode.conflict);
        var short = false;
        final sold = <({String offerId, String name, String size, int qty})>[];
        for (final e in items.entries) {
          final s = _offer(e.key);
          _stock(s.copy(onHand: s.onHand - e.value, stale: false, stockUpdatedAt: now()));
          short = short || s.onHand - e.value < s.reserved;
          sold.add((offerId: s.offerId, name: '${s.brandName} ${s.name}', size: s.size, qty: e.value));
        }
        final by = _helpers.where((h) => h.phone == _who).firstOrNull?.name;
        _sales = [CounterSale(id: _id('sale'), at: now(), by: by, items: sold, shortForOrders: short), ..._sales];
      });

  @override
  Future<List<CounterSale>> salesToday() async {
    await _net();
    final today = dateKey(now());
    return [for (final s in _sales) if (dateKey(s.at) == today) s];
  }

  @override
  Future<void> undoSale(String key, String id) => _once(key, () {
        final sale = _sales.firstWhere((s) => s.id == id);
        _require(sale.canUndo && !sale.undone, ApiCode.conflict);
        for (final i in sale.items) {
          final s = _offer(i.offerId);
          _stock(s.copy(onHand: s.onHand + i.qty));
        }
        _sales = [for (final s in _sales) s.id == id ? CounterSale(id: s.id, at: s.at, by: s.by, items: s.items, undone: true, canUndo: false) : s];
      });

  @override
  Future<String?> barcode(String code) async {
    await _net();
    return _barcodes[code];
  }

  @override
  Future<void> linkBarcode(String code, String offerId) => _do(() {
        _require(RegExp(r'^[A-Za-z0-9._-]{4,64}$').hasMatch(code), ApiCode.validation);
        _barcodes[code] = _offer(offerId).offerId;
      });

  @override
  Future<void> acceptPartial(String key, String partId, Map<String, int> have) => _once(key, () {
        final o = _order(partId);
        _require(o.status == PartStatus.placed && !o.invoiceUploaded);
        _require(o.lines.every((l) => (have[l.key] ?? -1) >= 0 && have[l.key]! <= l.qty), ApiCode.validation);
        final kept = [for (final l in o.lines) if (have[l.key]! > 0) l.withQty(have[l.key]!)];
        final rest = [for (final l in o.lines) if (have[l.key]! < l.qty) l.withQty(l.qty - have[l.key]!)];
        _require(kept.isNotEmpty && rest.isNotEmpty, ApiCode.validation);
        int net(List<OrderLine> lines) => lines.fold(0, (a, l) => a + l.unitNetPaise * l.qty);
        int price(List<OrderLine> lines) => lines.fold(0, (a, l) => a + l.unitPricePaise * l.qty);
        _hold(rest, -1);
        for (final l in rest) {
          final s = _bySku(l.sku);
          _stock(s.copy(onHand: s.reserved));
        }
        _put(o.copy(status: PartStatus.accepted, lines: kept, netPayablePaise: net(kept), invoiceAmountPaise: price(kept)));
        final gone = o.copy(status: PartStatus.rejected, lines: rest, netPayablePaise: net(rest), invoiceAmountPaise: price(rest)).toJson()..['id'] = '${o.id}-rest';
        _put(PartnerOrder.fromJson(gone));
      });

  @override
  Future<void> logout() async {}

  @override
  Duration get pollEvery => const Duration(seconds: 20);

  @override
  Future<Snapshot> fetch() async {
    await _net();
    final t = now();
    // The server works out what is stale.
    _data = _data.copy(stock: [for (final s in _data.stock) s.copy(stale: t.difference(s.stockUpdatedAt) > const Duration(days: 3, hours: 12))]);
    _data = _data.copy(settlements: [for (final s in _data.settlements) _due(s)]);
    // Whoever signed in sees their own name and number.
    final me = _helpers.where((h) => h.phone == _who).firstOrNull;
    return _data.copy(personName: me?.name ?? demoPerson, personPhone: me?.phone ?? demoPhone);
  }

  Settlement _due(Settlement s) {
    if (!s.coming) return s;
    final order = _data.orders.where((o) => o.id == s.partId).firstOrNull;
    final held = order != null && !order.invoiceUploaded;
    return Settlement(
        id: s.id,
        partId: s.partId,
        orderNumber: s.orderNumber,
        netPaise: s.netPaise,
        adjustmentPaise: s.adjustmentPaise,
        status: s.status,
        createdAt: s.createdAt,
        expectedOn: held ? null : dateKey(s.createdAt.add(const Duration(days: 3))),
        holdReason: held ? 'invoice_missing' : null);
  }

  PartnerOrder _order(String id) => _data.orders.firstWhere((o) => o.id == id, orElse: () => throw const ApiException(ApiCode.notFound));
  StockItem _bySku(String sku) => _data.stock.firstWhere((s) => s.sku == sku);
  StockItem _offer(String offerId) => _data.stock.firstWhere((s) => s.offerId == offerId, orElse: () => throw const ApiException(ApiCode.notFound));

  void _put(PartnerOrder o) => _data = _data.copy(orders: _data.orders.any((e) => e.id == o.id) ? [for (final e in _data.orders) e.id == o.id ? o : e] : [o, ..._data.orders]);
  /// A change to a count moves its version on, as the server's does.
  void _stock(StockItem s) =>
      _data = _data.copy(stock: [for (final e in _data.stock) e.offerId == s.offerId ? (s.onHand != e.onHand || s.damaged != e.damaged ? s.copy(version: e.version + 1) : s) : e]);
  void _require(bool ok, [ApiCode code = ApiCode.invalidState]) {
    if (!ok) throw ApiException(code);
  }

  void _hold(List<OrderLine> lines, [int sign = 1]) {
    for (final l in lines) {
      final s = _bySku(l.sku);
      final reserved = s.reserved + sign * l.qty;
      _stock(s.copy(reserved: reserved < 0 ? 0 : reserved));
    }
  }

  @override
  Future<void> confirmStockCheck(String key, String partId, bool available, {String? reason}) => _once(key, () {
        final o = _order(partId);
        _require(o.status == PartStatus.awaitingConfirmation);
        if (available) {
          _require(o.lines.every((l) => _bySku(l.sku).free >= l.qty), ApiCode.outOfStock);
          _hold(o.lines);
          _put(o.copy(status: PartStatus.reserved));
        } else {
          _put(o.copy(status: PartStatus.rejected));
        }
      });

  @override
  Future<void> accept(String key, String partId) => _once(key, () {
        final o = _order(partId);
        _require(o.status == PartStatus.placed);
        _put(o.copy(status: PartStatus.accepted));
      });

  @override
  Future<void> reject(String key, String partId, String reason) => _once(key, () {
        final o = _order(partId);
        _require(o.status == PartStatus.placed || o.status == PartStatus.accepted);
        _require(reason.trim().length >= 3, ApiCode.validation);
        _hold(o.lines, -1);
        _put(o.copy(status: PartStatus.rejected));
      });

  @override
  Future<String> upload(String purpose, String fileName, Uint8List bytes) async {
    await _net();
    _require(bytes.isNotEmpty && bytes.length <= 8 * 1024 * 1024, ApiCode.validation);
    return _id('file');
  }

  @override
  Future<void> invoice(String key, String partId, {required String fileId, required String invoiceNumber, required int amountPaise}) => _once(key, () {
        final o = _order(partId);
        _require(o.paid && o.status != PartStatus.placed && o.status != PartStatus.cancelled && o.status != PartStatus.rejected);
        _require(!o.invoiceUploaded, ApiCode.conflict);
        _require(invoiceNumber.trim().isNotEmpty && amountPaise == o.invoiceAmountPaise, ApiCode.validation);
        _put(o.copy(invoiceUploaded: true));
      });

  @override
  Future<void> ready(String key, String partId, {List<String> fileIds = const [], List<String> dotCodes = const []}) => _once(key, () {
        final o = _order(partId);
        _require(o.status == PartStatus.accepted);
        _put(o.copy(status: PartStatus.ready));
      });

  @override
  Future<void> dispatch(String key, String partId, {String? otp}) => _once(key, () {
        final o = _order(partId);
        _require(o.status == PartStatus.ready && o.destination.type != DestinationType.atPartner);
        _require(o.invoiceUploaded); // contract 1.1: the bill is on record before the tyres leave
        if (o.collectCodeRequired) _require(otp == _codes[partId], ApiCode.otpInvalid);
        _put(o.copy(status: PartStatus.inTransit));
      });

  @override
  Future<void> handover(String key, String partId, String otp) => _once(key, () {
        final o = _order(partId);
        _require(o.way == Way.customerCollects || o.way == Way.youDeliver);
        _require(otp == _codes[partId], ApiCode.otpInvalid);
        _require(o.status == PartStatus.ready || o.status == PartStatus.inTransit);
        _require(o.invoiceUploaded);
        _fulfil(o);
      });

  /// The tyres leave the books and the payout is raised.
  void _fulfil(PartnerOrder o) {
    for (final l in o.lines) {
      final s = _bySku(l.sku);
      _stock(s.copy(onHand: s.onHand < l.qty ? 0 : s.onHand - l.qty, reserved: s.reserved < l.qty ? 0 : s.reserved - l.qty));
    }
    _put(o.copy(status: PartStatus.fulfilled));
    _data = _data.copy(settlements: [
      Settlement(id: _id('set'), partId: o.id, orderNumber: o.orderNumber, netPaise: o.netPayablePaise, status: SettlementStatus.pending, createdAt: now()),
      ..._data.settlements,
    ]);
  }

  @override
  Future<void> ackEvent(String eventId) => _do(() => _data = _data.copy(events: [for (final e in _data.events) e.id == eventId && e.ackedAt == null ? e.acked(now()) : e]));

  @override
  Future<void> receiveReturn(String key, String changeId, {required ReturnCondition condition, List<String> fileIds = const []}) => _once(key, () {
        final c = _data.changes.firstWhere((c) => c.id == changeId, orElse: () => throw const ApiException(ApiCode.notFound));
        _require(c.waiting);
        _data = _data.copy(changes: [for (final e in _data.changes) e.id == changeId ? e.got(condition) : e]);
      });

  @override
  Future<int?> adjustStock(String key, String offerId, {required int delta, int damagedDelta = 0, required String reason}) async {
    await _once(key, () {
      final s = _offer(offerId);
      _require(s.onHand + delta >= 0 && s.damaged + damagedDelta >= 0, ApiCode.conflict);
      _stock(s.copy(onHand: s.onHand + delta, damaged: s.damaged + damagedDelta, stockUpdatedAt: now(), stale: false));
    });
    return _offer(offerId).version;
  }

  @override
  Future<int?> updateStock(String offerId, {int? onHand, int? damaged, bool? sellAtMrp, int? proposedNetPricePaise, int? version}) async {
        await _do(() {
        final s = _offer(offerId);
        _require((onHand ?? 0) >= 0 && (damaged ?? 0) >= 0, ApiCode.validation);
        _require(version == null || s.version == version, ApiCode.stockChanged);
        _stock(s.copy(
            onHand: onHand,
            damaged: damaged,
            sellAtMrp: sellAtMrp,
            proposedNetPricePaise: proposedNetPricePaise,
            stockUpdatedAt: onHand == null ? null : now(),
            stale: onHand == null ? null : false));
      });
        return _offer(offerId).version;
      }

  @override
  Future<void> confirmStock(String offerId) => _do(() => _stock(_offer(offerId).copy(stockUpdatedAt: now(), stale: false)));

  @override
  Future<BulkResult> bulkStock(Map<String, int> onHandBySku, {Map<String, int> versions = const {}}) async {
    var updated = 0;
    final unknown = <String>[];
    await _do(() {
      for (final e in onHandBySku.entries) {
        final s = _data.stock.where((s) => s.sku == e.key).firstOrNull;
        if (s == null || (versions[e.key] != null && versions[e.key] != s.version)) {
          unknown.add(e.key);
        } else {
          _stock(s.copy(onHand: e.value, stockUpdatedAt: now(), stale: false));
          updated++;
        }
      }
    });
    return BulkResult(updated, unknown);
  }

  @override
  Future<List<CatalogItem>> catalog(String query) async {
    await _net();
    String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final offered = {for (final s in _data.stock) s.sku};
    return [
      for (final p in [...extraProducts, ...products])
        if (plain('${p.sku}${p.name}${p.size}').contains(plain(query)))
          CatalogItem(productId: 'product-${p.sku}', sku: p.sku, name: p.name, size: p.size, brandName: 'CEAT', mrpPaise: p.mrp * 100, offered: offered.contains(p.sku), condition: p.condition),
    ];
  }

  @override
  Future<void> addOffer({required String productId, required int netPricePaise, required int onHand, String? retreader, String? inspectionNote}) => _do(() {
        final p = productBySku(productId.replaceFirst('product-', ''));
        _require(!_data.stock.any((s) => s.sku == p.sku), ApiCode.conflict);
        _require(netPricePaise >= 100 && onHand >= 0, ApiCode.validation);
        if (p.condition != Condition.brandNew) _require((retreader ?? '').isNotEmpty && (inspectionNote ?? '').isNotEmpty, ApiCode.validation);
        _data = _data.copy(stock: [
          ..._data.stock,
          StockItem(
              offerId: 'offer-${p.sku}',
              productId: productId,
              sku: p.sku,
              brandName: 'CEAT',
              name: p.name,
              size: p.size,
              segment: p.segment,
              condition: p.condition,
              type: p.type,
              onHand: onHand,
              netPricePaise: netPricePaise,
              mrpPaise: p.mrp * 100,
              status: OfferStatus.pendingApproval,
              stockUpdatedAt: now()),
        ]);
      });

  void _ticket(String topic, String message) {
    final n = 101 + _data.tickets.length;
    _data = _data.copy(tickets: [
      Ticket(id: 'ticket-$n', number: 'HELP-$n', topic: topic, status: 'open', createdAt: now(), messages: [TicketMessage(now(), 'you', message)]),
      ..._data.tickets,
    ]);
  }

  @override
  Future<void> openTicket(String topic, String message, {String? orderId}) => _do(() => _ticket(topic, message));

  @override
  Future<String> registerDevice(String token, {String? model}) async => 'off';

  @override
  Future<void> removeDevice(String token) async {}

  @override
  Future<bool> testPush() async => false;

  @override
  Future<void> updateJob(String jobId, {JobStatus? status, bool? fitmentVerified, String? refusedFitmentReason, String? otp}) => _do(() {
        final job = _data.jobs.firstWhere((j) => j.id == jobId, orElse: () => throw const ApiException(ApiCode.notFound));
        var next = job;
        if (status == JobStatus.checkedIn) {
          _require(job.next == JobNext.checkIn);
          next = job.copy(status: status, next: JobNext.start);
        } else if (status == JobStatus.inProgress) {
          _require(job.next == JobNext.start);
          next = job.copy(status: status, next: JobNext.checkFitment);
        } else if (fitmentVerified == true) {
          _require(job.next == JobNext.checkFitment);
          next = job.copy(fitmentVerified: true, next: JobNext.finish);
        } else if (status == JobStatus.completed) {
          _require(job.next == JobNext.finish);
          _require(!job.needsCustomerCode || otp == sampleJobCode, ApiCode.otpInvalid);
          next = job.copy(status: status, next: JobNext.none);
        }
        _data = _data.copy(jobs: [for (final j in _data.jobs) j.id == jobId ? next : j]);
      });

  @override
  Future<void> pause(DateTime? until) => _do(() => _shop(pausedUntil: until));

  @override
  Future<void> setWeek(List<DayHours> days) => _do(() => _shop(week: days, pausedUntil: _data.availability.pausedUntil));

  @override
  Future<void> setHolidays(List<Holiday> holidays) => _do(() => _shop(holidays: holidays, pausedUntil: _data.availability.pausedUntil));

  /// Works out open or closed, as the server does.
  void _shop({DateTime? pausedUntil, List<DayHours>? week, List<Holiday>? holidays}) {
    final a = _data.availability;
    final days = week ?? (a.week.isEmpty ? [for (var d = 0; d < 7; d++) DayHours(day: d)] : a.week);
    final off = holidays ?? a.holidays;
    final at = now();
    final paused = pausedUntil != null && pausedUntil.isAfter(at) ? pausedUntil : null;
    final today = days.firstWhere((d) => d.day == at.weekday % 7, orElse: () => DayHours(day: at.weekday % 7));
    final time = '${'${at.hour}'.padLeft(2, '0')}:${'${at.minute}'.padLeft(2, '0')}';
    final reason = paused != null
        ? ShopState.paused
        : off.any((h) => h.date == dateKey(at))
            ? ShopState.holiday
            : !today.open
                ? ShopState.closedDay
                : time.compareTo(today.from) < 0 || time.compareTo(today.to) >= 0
                    ? ShopState.outsideHours
                    : ShopState.open;
    _data = _data.copy(availability: Availability(openNow: reason == ShopState.open, reason: reason, pausedUntil: paused, nextOpenAt: paused, week: days, holidays: off));
  }

  @override
  Future<void> requestProfileChange(String message) => _do(() => _ticket('other', 'Profile change request: $message'));

  @override
  Future<String> statement(DateTime from, DateTime to) async {
    await _net();
    final start = DateTime(from.year, from.month, from.day), end = DateTime(to.year, to.month, to.day + 1);
    final list = _data.settlements.where((s) => !s.createdAt.isBefore(start) && s.createdAt.isBefore(end)).toList().reversed;
    return [
      'settlement_id,order,net_rupees,adjustment_rupees,status,reference,created_at',
      for (final s in list) [s.id, s.orderNumber, s.netPaise / 100, s.adjustmentPaise / 100, s.status.wire, s.reference ?? '', s.createdAt.toUtc().toIso8601String()].join(','),
      '',
    ].join('\r\n');
  }

  // Demo controls: what the rest of the system would do. Tests use them too.

  /// The code the customer or runner of this order will say.
  String codeFor(String partId) => _codes[partId] ?? '';

  Future<void> _push() async {
    await _save();
    _events.add(null);
  }

  void _event(EventKind kind, PartnerOrder o, String message, {bool needsAck = false}) => _data = _data.copy(events: [
        ..._data.events,
        PartnerEvent(id: _id('event'), at: now(), kind: kind, partId: o.id, orderNumber: o.orderNumber, message: message, needsAck: needsAck),
      ]);

  PartnerOrder _arrive(Product p, int qty, Destination to, PartStatus status, Billing buyer, ServiceType service) {
    final number = 'TI-${_next++}';
    final o = sampleOrder(number, now(), [p.line(qty)], to, status, buyer, service: service, collectCode: to.type == DestinationType.collectByRunner);
    _put(o);
    _codes[o.id] = '${1000 + _next * 37 % 9000}';
    return o;
  }

  Future<String> demoNewOrder() async {
    final n = _next % 3;
    final o = _arrive(
        productBySku(const ['CEAT-18565R15', 'CEAT-10080-17', 'CEAT-16580R14'][n]),
        n == 1 ? 2 : 4,
        const [toShop, toImran, byRunner][n],
        PartStatus.placed,
        const [buyerAsha, buyerImran, buyerSunil][n],
        const [ServiceType.partner, ServiceType.delivery, ServiceType.partner][n]);
    _hold(o.lines);
    _event(EventKind.newOrder, o, 'New paid order ${o.orderNumber}. Accept it.');
    await _push();
    return o.id;
  }

  /// A customer is waiting to pay until the partner says the tyres are there.
  Future<String> demoStockCheck() async {
    final o = _arrive(productBySku('CEAT-145R12'), 4, toShop, PartStatus.awaitingConfirmation, buyerSunil, ServiceType.partner);
    _event(EventKind.stockCheck, o, 'Please confirm stock for order ${o.orderNumber}.', needsAck: true);
    await _push();
    return o.id;
  }

  /// The customer changes the quantity of an accepted order.
  Future<bool> demoModify() async {
    final o = _data.orders.where((o) => o.status == PartStatus.accepted).firstOrNull;
    if (o == null) return false;
    final first = o.lines.first;
    final lines = [first.withQty(first.qty > 1 ? first.qty - 1 : 2), ...o.lines.skip(1)];
    _hold(o.lines, -1);
    _hold(lines);
    _put(o.copy(
        lines: lines,
        netPayablePaise: lines.fold<int>(0, (a, l) => a + l.unitNetPaise * l.qty),
        invoiceAmountPaise: lines.fold<int>(0, (a, l) => a + l.unitPricePaise * l.qty),
        invoiceUploaded: false));
    _event(EventKind.orderChanged, o, 'Order ${o.orderNumber} was changed by the customer. Check the items and time.', needsAck: true);
    await _push();
    return true;
  }

  Future<bool> demoCancel() async {
    final o = _data.orders.where((o) => o.status == PartStatus.accepted || o.status == PartStatus.ready).firstOrNull;
    if (o == null) return false;
    _hold(o.lines, -1);
    _put(o.copy(status: PartStatus.cancelled));
    _event(EventKind.orderCancelled, o, 'Order ${o.orderNumber} was cancelled. Do not prepare it.', needsAck: true);
    await _push();
    return true;
  }

  /// Tyre It approves a customer's replacement of one tyre they already have.
  Future<bool> demoReturn() async {
    final o = _data.orders.where((o) => o.delivered && !_data.changes.any((c) => c.partId == o.id)).firstOrNull;
    if (o == null) return false;
    final line = o.lines.first;
    _data = _data.copy(changes: [
      ..._data.changes,
      ChangeRequest(id: _id('change'), orderNumber: o.orderNumber, partId: o.id, type: ChangeType.replacement, status: ChangeStatus.approved, name: line.name, size: line.size, qty: 1, newName: line.name, newSize: line.size),
    ]);
    _event(EventKind.changeRequest, o, 'The replacement on order ${o.orderNumber} is approved.', needsAck: true);
    await _push();
    return true;
  }
}
