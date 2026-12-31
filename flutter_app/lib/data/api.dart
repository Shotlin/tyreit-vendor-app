import 'dart:math';
import 'dart:typed_data';
import 'models.dart';

/// Everything the app asks of the backend goes through this one interface, named
/// after `Tyre It Backend/contract/`. `MockApi` plays the server in sample mode;
/// `HttpApi` talks to the real one.
///
/// Order actions carry an idempotency [key], reused on a retry, so a lost reply
/// on a bad network cannot do the same thing twice (spec API-02).
abstract class PartnerApi {
  /// POST /v1/auth/otp/request with audience `partner`.
  Future<CodeRequest> requestCode(String phone);

  /// POST /v1/auth/otp/verify.
  Future<void> verifyCode(String requestId, String code, {required String lang});
  Future<void> logout();

  /// The partner's own record, orders, stock, events, payouts and tickets.
  Future<Snapshot> fetch();

  /// Fires when there is something new to fetch. The real server is also polled.
  Stream<void> get events;

  /// How long to wait before asking for news again; the server says.
  Duration get pollEvery;

  Future<void> confirmStockCheck(String key, String partId, bool available, {String? reason});
  Future<void> accept(String key, String partId);
  Future<void> reject(String key, String partId, String reason);

  /// POST /v1/files; returns the file id. [purpose] is `invoice` or `proof`.
  Future<String> upload(String purpose, String fileName, Uint8List bytes);
  Future<void> invoice(String key, String partId, {required String fileId, required String invoiceNumber, required int amountPaise});
  Future<void> ready(String key, String partId, {List<String> fileIds, List<String> dotCodes});

  /// Sent out to the customer, or handed to a runner ([otp] is the runner's code).
  Future<void> dispatch(String key, String partId, {String? otp});

  /// Given to the customer, against the customer's code.
  Future<void> handover(String key, String partId, String otp);
  Future<void> ackEvent(String eventId);

  /// Records the old tyre that came back on an approved return or replacement.
  Future<void> receiveReturn(String key, String changeId, {required ReturnCondition condition, List<String> fileIds});

  /// Adds [delta] tyres to the shelf (negative takes away) and moves [damagedDelta]
  /// aside. Sent again with the same [key], it is still done only once.
  Future<int?> adjustStock(String key, String offerId, {required int delta, int damagedDelta, required String reason});

  /// A full count. With [version], the server refuses it if the count has changed
  /// since. Returns the new version, as [adjustStock] does.
  Future<int?> updateStock(String offerId, {int? onHand, int? damaged, bool? sellAtMrp, int? proposedNetPricePaise, int? version});

  /// "The count is still right."
  Future<void> confirmStock(String offerId);
  Future<BulkResult> bulkStock(Map<String, int> onHandBySku, {Map<String, int> versions});
  Future<List<CatalogItem>> catalog(String query);
  Future<void> addOffer({required String productId, required int netPricePaise, required int onHand, String? retreader, String? inspectionNote});

  Future<void> openTicket(String topic, String message, {String? orderId});
  /// A helper takes orders and counts stock, and is never shown money.
  bool get helper;
  Future<List<Helper>> helpers();
  Future<void> addHelper(String key, String name, String phone);
  Future<void> removeHelper(String id);

  /// Takes tyres sold at the counter off the shelf: offer id to how many.
  Future<void> sell(String key, Map<String, int> items);
  Future<List<CounterSale>> salesToday();
  Future<void> undoSale(String key, String id);

  /// The offer this shop has put on a barcode, or null when it is new.
  Future<String?> barcode(String code);
  Future<void> linkBarcode(String code, String offerId);

  /// Accepts the tyres the shop has; [have] names every line of the order.
  Future<void> acceptPartial(String key, String partId, Map<String, int> have);

  Future<ShopNumbers> numbers();
  Future<AlertSettings> alertSettings();
  Future<AlertSettings> saveAlerts(bool whatsapp, String? number);

  /// Sends one message now; true when it went (or would have, in test mode).
  Future<bool> testAlert();
  Future<List<Claim>> claims();

  /// [claim] has the names of the contract: tyreName, damage, fileIds, …
  Future<String> addClaim(String key, Map<String, Object?> claim);

  Future<BillSetup> billSetup();

  /// [input] has the names of the contract: gstin, prefix, address, …
  Future<BillSetup> saveBillSetup(Map<String, Object?> input);
  Future<OrderBill> orderBill(String partId);

  /// The bill as a PDF marked DRAFT, to check before it is made.
  Future<Uint8List> draftBill(String partId);

  /// Gives the bill its number and attaches it to the order. It cannot be changed afterwards.
  Future<void> issueBill(String key, String partId, {String? buyerName, String? buyerAddress});
  Future<Uint8List> billPdf(String url);

  /// Says where to ring. Answers live, simulated or off.
  Future<String> registerDevice(String token, {String? model});
  Future<void> removeDevice(String token);

  /// Asks the server to ring this account's phones; true if it really sent.
  Future<bool> testPush();

  /// Moves a booking on. Finishing needs the customer's code when the job says so.
  Future<void> updateJob(String jobId, {JobStatus? status, bool? fitmentVerified, String? refusedFitmentReason, String? otp});

  /// Closed until [until] and open again by itself; null reopens now.
  Future<void> pause(DateTime? until);

  /// The weekly hours, all seven days.
  Future<void> setWeek(List<DayHours> days);

  /// Planned days off from today on. Replaces the list.
  Future<void> setHolidays(List<Holiday> holidays);
  Future<void> requestProfileChange(String message);

  /// Payouts between two days as CSV.
  Future<String> statement(DateTime from, DateTime to);
}

class CodeRequest {
  final String requestId;

  /// Sent only by a development or sample server.
  final String? devCode;
  const CodeRequest(this.requestId, [this.devCode]);
}

class BulkResult {
  final int updated;
  final List<String> unknownSkus;
  const BulkResult(this.updated, [this.unknownSkus = const []]);
}

/// The contract's error codes that the app tells apart, plus [offline].
enum ApiCode {
  offline,
  validation,
  unauthenticated,
  forbidden,
  notFound,
  conflict,
  invalidState,
  otpInvalid,
  otpLocked,
  accountDisabled,
  notInvited,
  outOfStock,
  rateLimited,
  conditionDisabled,
  stockChanged,
  unavailable,
  internal,
  idempotencyInProgress,
  paymentProvider,
  other;

  /// The server did not say no; the same request may work later.
  bool get temporary => switch (this) { offline || unavailable || internal || rateLimited || idempotencyInProgress || paymentProvider => true, _ => false };

  /// 'OTP_INVALID' becomes [otpInvalid].
  static ApiCode parse(Object? code) {
    final name = '$code'.toLowerCase().replaceAllMapped(RegExp(r'_(\w)'), (m) => m[1]!.toUpperCase());
    return values.firstWhere((v) => v.name == name, orElse: () => other);
  }
}

class ApiException implements Exception {
  final ApiCode code;
  const ApiException(this.code);
  @override
  String toString() => 'ApiException(${code.name})';
}

/// A fresh random UUID (version 4) for one user action.
String uuid([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class Snapshot {
  final PartnerProfile partner;

  /// The signed-in person.
  final String personName, personPhone;
  final List<StockItem> stock;
  final List<PartnerOrder> orders;
  final List<PartnerEvent> events;
  final List<Settlement> settlements;
  final List<Ticket> tickets;
  final List<ChangeRequest> changes;
  final Availability availability;
  final List<Job> jobs;
  final AppConfig config;
  const Snapshot(
      {required this.partner,
      this.personName = '',
      this.personPhone = '',
      required this.stock,
      required this.orders,
      required this.events,
      required this.settlements,
      required this.tickets,
      this.changes = const [],
      this.availability = const Availability(),
      this.jobs = const [],
      this.config = const AppConfig()});

  Snapshot copy({List<StockItem>? stock, List<PartnerOrder>? orders, List<PartnerEvent>? events, List<Settlement>? settlements, List<Ticket>? tickets, List<ChangeRequest>? changes, Availability? availability, List<Job>? jobs, String? personName, String? personPhone}) => Snapshot(
      partner: partner,
      personName: personName ?? this.personName,
      personPhone: personPhone ?? this.personPhone,
      stock: stock ?? this.stock,
      orders: orders ?? this.orders,
      events: events ?? this.events,
      settlements: settlements ?? this.settlements,
      tickets: tickets ?? this.tickets,
      changes: changes ?? this.changes,
      availability: availability ?? this.availability,
      jobs: jobs ?? this.jobs,
      config: config);

  Map<String, Object?> toJson() => {
        'partner': partner.toJson(),
        'personName': personName,
        'personPhone': personPhone,
        'stock': [for (final s in stock) s.toJson()],
        'orders': [for (final o in orders) o.toJson()],
        'events': [for (final e in events) e.toJson()],
        'settlements': [for (final s in settlements) s.toJson()],
        'tickets': [for (final t in tickets) t.toJson()],
        'changes': [for (final c in changes) c.toJson()],
        'availability': availability.toJson(),
        'jobs': [for (final j in jobs) j.toJson()],
        'config': config.toJson(),
      };

  static Snapshot fromJson(Map<String, Object?> j) => Snapshot(
      partner: PartnerProfile.fromJson((j['partner'] as Map).cast()),
      personName: j['personName'] as String? ?? '',
      personPhone: j['personPhone'] as String? ?? '',
      stock: jsonList(j['stock'], StockItem.fromJson),
      orders: jsonList(j['orders'], PartnerOrder.fromJson),
      events: jsonList(j['events'], PartnerEvent.fromJson),
      settlements: jsonList(j['settlements'], Settlement.fromJson),
      tickets: jsonList(j['tickets'], Ticket.fromJson),
      changes: jsonList(j['changes'], ChangeRequest.fromJson),
      jobs: jsonList(j['jobs'], Job.fromJson),
      availability: j['availability'] == null ? const Availability() : Availability.fromJson((j['availability'] as Map).cast()),
      config: AppConfig.fromJson((j['config'] as Map? ?? const {}).cast()));
}
