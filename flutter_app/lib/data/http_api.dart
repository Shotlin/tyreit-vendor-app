import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/version.dart';
import 'api.dart';
import 'models.dart';

/// The real backend, as `Tyre It Backend/contract/openapi.json` describes it.
/// Built with `--dart-define=API_URL=http://localhost:4400`.
class HttpApi implements PartnerApi {
  static const _k = 'tyreit.partner.session.v1';

  /// The sign-in tokens: on Android encrypted with a key held in the keystore.
  static const _vault = FlutterSecureStorage();
  final Uri base;
  final http.Client client;
  final Duration timeout;
  String? _access, _refresh, _phone, _name;
  Future<bool>? _refreshing;
  final _events = StreamController<void>.broadcast();

  HttpApi(String url, {http.Client? client, this.timeout = const Duration(seconds: 25)})
      : base = Uri.parse(url.endsWith('/') ? url.substring(0, url.length - 1) : url),
        client = client ?? http.Client();

  bool get signedIn => _refresh != null;

  bool _helper = false;

  @override
  bool get helper => _helper;

  Future<void> load() async {
    // Early builds kept the session in ordinary storage.
    await (await SharedPreferences.getInstance()).remove(_k);
    try {
      final s = await _vault.read(key: _k);
      if (s == null) return;
      final j = (jsonDecode(s) as Map).cast<String, Object?>();
      _access = j['access'] as String?;
      _refresh = j['refresh'] as String?;
      _phone = j['phone'] as String?;
      _name = j['name'] as String?;
      _helper = j['helper'] == true;
    } catch (_) {/* sign in again */}
  }

  Future<void> _keep(Map<String, Object?> tokens) async {
    final user = (tokens['user'] as Map).cast<String, Object?>();
    _access = tokens['accessToken'] as String;
    _refresh = tokens['refreshToken'] as String;
    _phone = user['phone'] as String?;
    _name = user['name'] as String?;
    _helper = user['role'] == 'helper';
    try {
      await _vault.write(key: _k, value: jsonEncode({'access': _access, 'refresh': _refresh, 'phone': _phone, 'name': _name, 'helper': _helper}));
    } catch (_) {/* signed in until the app closes */}
  }

  Future<void> _forget() async {
    _stale();
    _access = _refresh = _phone = _name = null;
    try {
      await _vault.delete(key: _k);
    } catch (_) {/* the server has ended it either way */}
  }

  /// One request. A network failure is [ApiCode.offline]; an expired access
  /// token is renewed once and the request repeated.
  Future<http.Response> _send(String method, String path, {Object? json, Uint8List? bytes, String? type, Map<String, String>? query, String? key, bool auth = true, bool again = false}) async {
    final request = http.Request(method, base.replace(path: '${base.path}$path', queryParameters: query));
    if (auth && _access != null) request.headers['authorization'] = 'Bearer $_access';
    if (key != null) request.headers['idempotency-key'] = key;
    if (json != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode(json);
    } else if (bytes != null) {
      request.headers['content-type'] = type!;
      request.bodyBytes = bytes;
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await client.send(request).timeout(timeout)).timeout(timeout);
    } catch (_) {
      throw const ApiException(ApiCode.offline);
    }
    if (response.statusCode < 300) return response;
    var code = ApiCode.other;
    try {
      code = ApiCode.parse(((jsonDecode(utf8.decode(response.bodyBytes)) as Map)['error'] as Map)['code']);
    } catch (_) {/* not the contract's error shape */}
    // A proxy or a restarting server answers in its own words: that is not a refusal.
    final status = response.statusCode;
    if (code == ApiCode.other && (status >= 500 || status == 429 || status == 408)) code = ApiCode.unavailable;
    if (auth && code == ApiCode.unauthenticated) {
      if (!again && await _renew()) return _send(method, path, json: json, bytes: bytes, type: type, query: query, key: key, again: true);
      await _forget();
    }
    throw ApiException(code);
  }

  /// The refresh token works once, so only one renewal may run at a time.
  Future<bool> _renew() => _refreshing ??= () async {
        final token = _refresh;
        if (token == null) return false;
        try {
          await _keep(await _json('POST', '/v1/auth/refresh', json: {'refreshToken': token}, auth: false));
          return true;
        } on ApiException catch (e) {
          // Only a real refusal ends the session, never a server having a bad minute.
          if (e.code.temporary) rethrow;
          return false;
        }
      }()
          .whenComplete(() => _refreshing = null);

  Future<Map<String, Object?>> _json(String method, String path, {Object? json, Uint8List? bytes, String? type, Map<String, String>? query, String? key, bool auth = true}) async {
    final r = await _send(method, path, json: json, bytes: bytes, type: type, query: query, key: key, auth: auth);
    try {
      return (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, Object?>();
    } catch (_) {
      throw const ApiException(ApiCode.unavailable);
    }
  }

  /// Follows `nextCursor` until the end, or [max] pages.
  Future<List<T>> _pages<T>(String path, T Function(Map<String, Object?>) of, {int max = 5}) async {
    final all = <T>[];
    String? cursor;
    for (var i = 0; i < max; i++) {
      final j = await _json('GET', path, query: {'limit': '100', 'cursor': ?cursor});
      all.addAll(jsonList(j['items'], of));
      cursor = j['nextCursor'] as String?;
      if (cursor == null) break;
    }
    return all;
  }

  @override
  Stream<void> get events => _events.stream;

  @override
  Future<CodeRequest> requestCode(String phone) async {
    final j = await _json('POST', '/v1/auth/otp/request', json: {'phone': phone, 'audience': 'partner'}, auth: false);
    return CodeRequest(j['requestId'] as String, j['devCode'] as String?);
  }

  @override
  Future<void> verifyCode(String requestId, String code, {required String lang}) async {
    final j = await _json('POST', '/v1/auth/otp/verify', json: {'requestId': requestId, 'code': code, 'lang': lang, 'device': 'Tyre It Partner'}, auth: false);
    if (!const ['dealer', 'helper'].contains((j['user'] as Map?)?['role'])) throw const ApiException(ApiCode.notInvited);
    _stale();
    await _keep(j);
  }

  @override
  Future<void> logout() async {
    try {
      await _send('POST', '/v1/auth/logout', json: const <String, Object?>{});
    } on ApiException {/* the session ends here either way */}
    await _forget();
  }

  Snapshot? _last;
  String? _cursor;
  DateTime _loaded = DateTime(0);
  int _pollSeconds = 20;

  @override
  Duration get pollEvery => Duration(seconds: _pollSeconds.clamp(10, 60));

  /// The next refresh reads everything again.
  void _stale() => _last = null;

  /// Usually one small request for what changed. Everything is read on the first
  /// call, when the server asks for it, and now and then for what the changes
  /// feed does not carry (tickets, shop details, settings).
  @override
  Future<Snapshot> fetch() async {
    if (_refresh == null) throw const ApiException(ApiCode.unauthenticated);
    final last = _last;
    if (last != null && _cursor != null && DateTime.now().difference(_loaded) < const Duration(minutes: 10)) {
      final news = await _json('GET', '/v1/partner/sync', query: {'since': _cursor!});
      if (news['full'] != true) return _last = await _merge(last, news);
    }
    // The cursor is taken first, so nothing that changes while the lists load is missed.
    // (This call also renews an expired token before the rest run together.)
    final start = await _json('GET', '/v1/partner/sync');
    final all = await _loadAll();
    _cursor = start['cursor'] as String?;
    _pollSeconds = (start['nextPollSeconds'] as num?)?.toInt() ?? 20;
    _loaded = DateTime.now();
    return _last = all;
  }

  /// [last] with the changes in; the very same object when nothing changed.
  Future<Snapshot> _merge(Snapshot last, Map<String, Object?> news) async {
    // Sent only when the dealer changed it. Opening and closing by the clock
    // changes nothing on the server, so it is asked when that time comes.
    final sent = news['availability'] as Map?;
    final availability = sent != null
        ? Availability.fromJson(sent.cast())
        : _turned(last.availability)
            ? Availability.fromJson(await _json('GET', '/v1/partner/availability'))
            : last.availability;
    final money = !_helper && news['moneyChanged'] == true, asked = news['changeRequestsChanged'] == true;
    final settlements = money ? await _pages('/v1/partner/settlements', Settlement.fromJson) : null;
    final changes = asked ? jsonList((await _json('GET', '/v1/partner/change-requests'))['items'], ChangeRequest.fromJson) : null;
    // Only now, so that a failure above asks for the same news again.
    _cursor = news['cursor'] as String;
    _pollSeconds = (news['nextPollSeconds'] as num?)?.toInt() ?? 20;
    if (news['changed'] != true && !money && !asked && jsonEncode(availability.toJson()) == jsonEncode(last.availability.toJson())) return last;
    final gone = {for (final id in news['removedOrderIds'] as List? ?? const []) '$id'};
    var events = _upsert(last.events, jsonList(news['events'], PartnerEvent.fromJson), (e) => e.id, atEnd: true);
    if (events.length > 200) events = events.sublist(events.length - 200);
    return last.copy(
        orders: [for (final o in _upsert(last.orders, jsonList(news['orders'], PartnerOrder.fromJson), (o) => o.id)) if (!gone.contains(o.id)) o],
        stock: _upsert(last.stock, jsonList(news['stock'], StockItem.fromJson), (s) => s.offerId),
        jobs: _upsert(last.jobs, jsonList(news['jobs'], Job.fromJson), (j) => j.id),
        events: events,
        availability: availability,
        settlements: settlements,
        changes: changes);
  }

  /// Whether the shop has opened or shut by the clock since [a] was read. Hours
  /// are India time.
  static bool _turned(Availability a) {
    final now = DateTime.now();
    if (!a.openNow) return a.nextOpenAt != null && !now.isBefore(a.nextOpenAt!);
    final there = now.toUtc().add(const Duration(hours: 5, minutes: 30));
    final today = a.week.where((d) => d.day == there.weekday % 7).firstOrNull;
    final time = '${'${there.hour}'.padLeft(2, '0')}:${'${there.minute}'.padLeft(2, '0')}';
    return today != null && (!today.open || time.compareTo(today.from) < 0 || time.compareTo(today.to) >= 0);
  }

  /// Replaces what is known by id and adds what is new.
  static List<T> _upsert<T>(List<T> old, List<T> news, String Function(T) id, {bool atEnd = false}) {
    if (news.isEmpty) return old;
    final changed = {for (final n in news) id(n): n};
    final known = {for (final o in old) id(o)};
    final added = [for (final n in changed.values) if (!known.contains(id(n))) n];
    return [if (!atEnd) ...added, for (final o in old) changed[id(o)] ?? o, if (atEnd) ...added];
  }

  Future<Snapshot> _loadAll() async {
    final partner = PartnerProfile.fromJson(await _json('GET', '/v1/partner/me'));
    // Future.wait, so that one failed request is reported as itself.
    final all = await Future.wait<Object>([
      _pages('/v1/partner/orders', PartnerOrder.fromJson),
      _pages('/v1/partner/stock', StockItem.fromJson, max: 20),
      _json('GET', '/v1/partner/events', query: {'limit': '100'}),
      _helper ? Future.value(<Settlement>[]) : _pages('/v1/partner/settlements', Settlement.fromJson),
      _helper ? Future.value(<String, Object?>{'items': const []}) : _json('GET', '/v1/tickets'),
      _json('GET', '/v1/partner/change-requests'),
      _json('GET', '/v1/partner/availability'),
      _json('GET', '/v1/partner/jobs'),
      _json('GET', '/v1/config', auth: false),
    ]);
    final orders = all[0] as List<PartnerOrder>, stock = all[1] as List<StockItem>, settlements = all[3] as List<Settlement>;
    final events = all[2] as Map<String, Object?>, tickets = all[4] as Map<String, Object?>, changes = all[5] as Map<String, Object?>, availability = all[6] as Map<String, Object?>, jobs = all[7] as Map<String, Object?>, config = all[8] as Map<String, Object?>;
    return Snapshot(
        partner: partner,
        personName: _name ?? '',
        personPhone: _phone ?? '',
        orders: orders,
        stock: stock,
        events: jsonList(events['items'], PartnerEvent.fromJson),
        settlements: settlements,
        tickets: jsonList(tickets['items'], Ticket.fromJson),
        changes: jsonList(changes['items'], ChangeRequest.fromJson),
        availability: Availability.fromJson(availability),
        jobs: jsonList(jobs['items'], Job.fromJson),
        config: AppConfig.fromJson(config));
  }

  Future<void> _order(String key, String partId, String action, Map<String, Object?> body) => _send('POST', '/v1/partner/orders/$partId/$action', json: body, key: key);

  @override
  Future<void> confirmStockCheck(String key, String partId, bool available, {String? reason}) => _order(key, partId, 'confirm-stock', {'available': available, 'reason': ?reason});
  @override
  Future<void> accept(String key, String partId) => _order(key, partId, 'accept', const {});
  @override
  Future<void> reject(String key, String partId, String reason) => _order(key, partId, 'reject', {'reason': reason});

  static const _types = {'pdf': 'application/pdf', 'png': 'image/png', 'jpg': 'image/jpeg', 'jpeg': 'image/jpeg'};

  @override
  Future<String> upload(String purpose, String fileName, Uint8List bytes) async {
    final type = _types[fileName.split('.').last.toLowerCase()] ?? 'image/jpeg';
    final j = await _json('POST', '/v1/files', bytes: bytes, type: type, query: {'purpose': purpose});
    return j['fileId'] as String;
  }

  @override
  Future<void> invoice(String key, String partId, {required String fileId, required String invoiceNumber, required int amountPaise}) async {
    await _order(key, partId, 'invoice', {'fileId': fileId, 'invoiceNumber': invoiceNumber, 'amountPaise': amountPaise});
    _stale(); // a payment that was waiting for this bill is waiting no longer
  }

  @override
  Future<void> ready(String key, String partId, {List<String> fileIds = const [], List<String> dotCodes = const []}) =>
      _order(key, partId, 'ready', {if (fileIds.isNotEmpty) 'fileIds': fileIds, if (dotCodes.isNotEmpty) 'dotCodes': dotCodes});

  @override
  Future<void> dispatch(String key, String partId, {String? otp}) => _order(key, partId, 'dispatch', {'otp': ?otp});

  @override
  Future<void> handover(String key, String partId, String otp) => _order(key, partId, 'handover', {'otp': otp});

  @override
  Future<void> ackEvent(String eventId) => _send('POST', '/v1/partner/events/$eventId/ack', json: const <String, Object?>{});

  @override
  Future<void> receiveReturn(String key, String changeId, {required ReturnCondition condition, List<String> fileIds = const []}) =>
      _send('POST', '/v1/partner/change-requests/$changeId/received', json: {'condition': condition.wire, if (fileIds.isNotEmpty) 'fileIds': fileIds}, key: key);

  @override
  Future<int?> adjustStock(String key, String offerId, {required int delta, int damagedDelta = 0, required String reason}) async {
    final j = await _json('POST', '/v1/partner/stock/$offerId/adjust', json: {'delta': delta, 'reason': reason, if (damagedDelta != 0) 'damagedDelta': damagedDelta}, key: key);
    return (j['version'] as num?)?.toInt();
  }

  @override
  Future<int?> updateStock(String offerId, {int? onHand, int? damaged, bool? sellAtMrp, int? proposedNetPricePaise, int? version}) async {
    final j = await _json('PATCH', '/v1/partner/stock/$offerId',
        json: {'version': ?version, 'onHand': ?onHand, 'damaged': ?damaged, 'sellAtMrp': ?sellAtMrp, 'proposedNetPricePaise': ?proposedNetPricePaise});
    return (j['version'] as num?)?.toInt();
  }

  @override
  Future<void> confirmStock(String offerId) => _send('POST', '/v1/partner/stock/$offerId/confirm', json: const <String, Object?>{});

  @override
  Future<BulkResult> bulkStock(Map<String, int> onHandBySku, {Map<String, int> versions = const {}}) async {
    final j = await _json('POST', '/v1/partner/stock/bulk', json: {
      'rows': [for (final e in onHandBySku.entries) {'sku': e.key, 'onHand': e.value, 'version': ?versions[e.key]}]
    });
    return BulkResult((j['updated'] as num).toInt(), [for (final e in j['errors'] as List) '${(e as Map)['sku']}']);
  }

  @override
  Future<List<CatalogItem>> catalog(String query) async =>
      jsonList((await _json('GET', '/v1/partner/catalog', query: query.isEmpty ? null : {'q': query}))['items'], CatalogItem.fromJson);

  @override
  Future<void> addOffer({required String productId, required int netPricePaise, required int onHand, String? retreader, String? inspectionNote}) => _send('POST', '/v1/partner/offers',
      json: {'productId': productId, 'netPricePaise': netPricePaise, 'onHand': onHand, 'retreader': ?retreader, 'inspectionNote': ?inspectionNote});

  @override
  Future<void> openTicket(String topic, String message, {String? orderId}) async {
    await _send('POST', '/v1/tickets', json: {'topic': topic, 'message': message, 'orderId': ?orderId});
    _stale();
  }

  @override
  Future<List<Helper>> helpers() async => jsonList((await _json('GET', '/v1/partner/helpers'))['items'], Helper.fromJson);

  @override
  Future<void> addHelper(String key, String name, String phone) => _send('POST', '/v1/partner/helpers', json: {'name': name, 'phone': phone}, key: key);

  @override
  Future<void> removeHelper(String id) => _send('POST', '/v1/partner/helpers/$id/remove', json: const <String, Object?>{});

  @override
  Future<void> sell(String key, Map<String, int> items) =>
      _send('POST', '/v1/partner/counter-sales', json: {'items': [for (final e in items.entries) {'offerId': e.key, 'qty': e.value}]}, key: key);

  @override
  Future<List<CounterSale>> salesToday() async => jsonList((await _json('GET', '/v1/partner/counter-sales'))['items'], CounterSale.fromJson);

  @override
  Future<void> undoSale(String key, String id) => _send('POST', '/v1/partner/counter-sales/$id/undo', json: const <String, Object?>{}, key: key);

  @override
  Future<String?> barcode(String code) async {
    try {
      return (await _json('GET', '/v1/partner/barcodes/${Uri.encodeComponent(code)}'))['offerId'] as String?;
    } on ApiException catch (e) {
      if (e.code == ApiCode.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<void> linkBarcode(String code, String offerId) => _send('PUT', '/v1/partner/barcodes/${Uri.encodeComponent(code)}', json: {'offerId': offerId});

  @override
  Future<void> acceptPartial(String key, String partId, Map<String, int> have) async {
    await _send('POST', '/v1/partner/orders/$partId/accept-partial',
        json: {'lines': [for (final e in have.entries) {'lineId': e.key, 'have': e.value}], 'reason': 'Only some in stock'}, key: key);
    _stale(); // the order is now two parts
  }

  @override
  Future<ShopNumbers> numbers() async => ShopNumbers.fromJson(await _json('GET', '/v1/partner/insights', query: {'days': '30'}));

  @override
  Future<AlertSettings> alertSettings() async => AlertSettings.fromJson(await _json('GET', '/v1/partner/alerts'));

  @override
  Future<AlertSettings> saveAlerts(bool whatsapp, String? number) async =>
      AlertSettings.fromJson(await _json('PUT', '/v1/partner/alerts', json: {'whatsapp': whatsapp, 'number': ?number}));

  @override
  Future<bool> testAlert() async => (await _json('POST', '/v1/partner/alerts/test', json: const <String, Object?>{}))['status'] == 'sent';

  @override
  Future<List<Claim>> claims() async => jsonList((await _json('GET', '/v1/partner/warranty-claims'))['items'], Claim.fromJson);

  @override
  Future<String> addClaim(String key, Map<String, Object?> claim) async => (await _json('POST', '/v1/partner/warranty-claims', json: claim, key: key))['number'] as String;

  @override
  Future<BillSetup> billSetup() async => BillSetup.fromJson(await _json('GET', '/v1/partner/bill-setup'));

  @override
  Future<BillSetup> saveBillSetup(Map<String, Object?> input) async => BillSetup.fromJson(await _json('PUT', '/v1/partner/bill-setup', json: input));

  @override
  Future<OrderBill> orderBill(String partId) async => OrderBill.fromJson(await _json('GET', '/v1/partner/orders/$partId/bill'));

  @override
  Future<Uint8List> draftBill(String partId) async => (await _send('GET', '/v1/partner/orders/$partId/bill/draft')).bodyBytes;

  @override
  Future<void> issueBill(String key, String partId, {String? buyerName, String? buyerAddress}) async {
    await _send('POST', '/v1/partner/orders/$partId/bill', json: {'buyerName': ?buyerName, 'buyerAddress': ?buyerAddress}, key: key);
    _stale();
  }

  /// The link is signed and lasts ten minutes, so it carries no sign-in.
  @override
  Future<Uint8List> billPdf(String url) async {
    final http.Response r;
    try {
      r = await client.get(base.resolve(url)).timeout(timeout);
    } catch (_) {
      throw const ApiException(ApiCode.offline);
    }
    if (r.statusCode >= 300) throw const ApiException(ApiCode.unavailable);
    return r.bodyBytes;
  }

  @override
  Future<String> registerDevice(String token, {String? model}) async =>
      '${(await _json('POST', '/v1/partner/devices', json: {'token': token, 'platform': 'android', 'appVersion': appVersion, 'model': ?model}))['delivery']}';

  @override
  Future<void> removeDevice(String token) => _send('POST', '/v1/partner/devices/remove', json: {'token': token});

  @override
  Future<bool> testPush() async {
    final said = await _json('POST', '/v1/partner/devices/test');
    return said['delivery'] == 'live' && (said['sent'] as num? ?? 0) > 0;
  }

  @override
  Future<void> updateJob(String jobId, {JobStatus? status, bool? fitmentVerified, String? refusedFitmentReason, String? otp}) =>
      _send('PATCH', '/v1/partner/jobs/$jobId', json: {'status': ?status?.wire, 'fitmentVerified': ?fitmentVerified, 'refusedFitmentReason': ?refusedFitmentReason, 'otp': ?otp});

  @override
  Future<void> pause(DateTime? until) => _send('PUT', '/v1/partner/availability/pause', json: {'until': until?.toUtc().toIso8601String()});

  @override
  Future<void> setWeek(List<DayHours> days) => _send('PUT', '/v1/partner/availability/week', json: {'days': [for (final d in days) d.toJson()]});

  @override
  Future<void> setHolidays(List<Holiday> holidays) => _send('PUT', '/v1/partner/availability/holidays', json: {'holidays': [for (final h in holidays) h.toJson()]});

  @override
  Future<void> requestProfileChange(String message) async {
    await _send('POST', '/v1/partner/profile-change-requests', json: {'message': message});
    _stale();
  }

  @override
  Future<String> statement(DateTime from, DateTime to) async {
    String day(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
    return utf8.decode((await _send('GET', '/v1/partner/statement', query: {'from': day(from), 'to': day(to)})).bodyBytes);
  }
}
