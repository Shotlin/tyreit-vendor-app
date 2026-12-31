/// The shapes of `Tyre It Backend/contract/` that the partner app uses, with the
/// contract's field and value names. Money is always whole paise.
library;

/// An enum whose contract spelling differs from its Dart name.
abstract interface class Wire {
  String get wire;
}

T wire<T extends Wire>(List<T> all, Object? value) => all.firstWhere((v) => v.wire == value, orElse: () => all.first);

/// The state of one part (one partner's share of a customer order).
enum PartStatus implements Wire {
  awaitingConfirmation('awaiting_confirmation'),
  reserved('reserved'),
  placed('placed'),
  accepted('accepted'),
  ready('ready'),
  inTransit('in_transit'),
  fulfilled('fulfilled'),
  completed('completed'),
  rejected('rejected'),
  cancelled('cancelled');

  const PartStatus(this.wire);
  @override
  final String wire;
}

enum ServiceType implements Wire {
  partner('partner'),
  pickup('pickup'),
  delivery('delivery');

  const ServiceType(this.wire);
  @override
  final String wire;
}

enum DestinationType implements Wire {
  atPartner('at_partner'),
  collectByRunner('collect_by_runner'),
  deliverToCustomer('deliver_to_customer');

  const DestinationType(this.wire);
  @override
  final String wire;
}

enum Segment implements Wire {
  twoWheeler('two_wheeler'),
  threeWheeler('three_wheeler'),
  passengerCar('passenger_car'),
  scv('scv'),
  lcv('lcv'),
  hcv('hcv'),
  tractor('tractor'),
  otr('otr');

  const Segment(this.wire);
  @override
  final String wire;
}

enum ProductType implements Wire {
  tyre('tyre'),
  tube('tube');

  const ProductType(this.wire);
  @override
  final String wire;
}

enum Condition implements Wire {
  brandNew('new'),
  retread('retread'),
  refurbished('refurbished'),
  used('used');

  const Condition(this.wire);
  @override
  final String wire;
}

enum OfferStatus implements Wire {
  pendingApproval('pending_approval'),
  active('active'),
  paused('paused'),
  rejected('rejected');

  const OfferStatus(this.wire);
  @override
  final String wire;
}

enum PartnerStatus implements Wire {
  draft('draft'),
  pendingReview('pending_review'),
  active('active'),
  suspended('suspended');

  const PartnerStatus(this.wire);
  @override
  final String wire;
}

enum SettlementStatus implements Wire {
  pending('pending'),
  processing('processing'),
  settled('settled'),
  reversed('reversed'),
  failed('failed');

  const SettlementStatus(this.wire);
  @override
  final String wire;
}

enum EventKind implements Wire {
  newOrder('new_order'),
  orderChanged('order_changed'),
  orderCancelled('order_cancelled'),
  changeRequest('change_request'),
  stockCheck('stock_check'),
  paymentReceived('payment_received'),
  payout('payout'),
  booking('booking'),
  warranty('warranty');

  const EventKind(this.wire);
  @override
  final String wire;
}

DateTime _time(Object? v) => DateTime.parse(v as String).toLocal();
DateTime? _timeOrNull(Object? v) => v == null ? null : _time(v);
String? _iso(DateTime? d) => d?.toUtc().toIso8601String();
int _int(Object? v) => (v as num?)?.toInt() ?? 0;
Map<String, Object?> _map(Object? v) => (v as Map).cast<String, Object?>();
List<T> jsonList<T>(Object? v, T Function(Map<String, Object?>) of) => [for (final e in (v as List?) ?? const []) of(_map(e))];

class OrderLine {
  final String sku, name, size;
  final ProductType type;
  final int qty, unitNetPaise, unitPricePaise;

  /// The server's id of the line; empty in sample data.
  final String id;
  String get key => id.isEmpty ? sku : id;
  const OrderLine({this.id = '', required this.sku, required this.name, required this.size, this.type = ProductType.tyre, required this.qty, required this.unitNetPaise, required this.unitPricePaise});

  OrderLine withQty(int n) => OrderLine(id: id, sku: sku, name: name, size: size, type: type, qty: n, unitNetPaise: unitNetPaise, unitPricePaise: unitPricePaise);

  Map<String, Object?> toJson() => {'id': id, 'sku': sku, 'name': name, 'size': size, 'type': type.wire, 'qty': qty, 'unitNetPaise': unitNetPaise, 'unitPricePaise': unitPricePaise};
  static OrderLine fromJson(Map<String, Object?> j) => OrderLine(
      id: j['id'] as String? ?? '',
      sku: j['sku'] as String,
      name: j['name'] as String,
      size: j['size'] as String,
      type: wire(ProductType.values, j['type']),
      qty: _int(j['qty']),
      unitNetPaise: _int(j['unitNetPaise']),
      unitPricePaise: _int(j['unitPricePaise']));
}

class Destination {
  final DestinationType type;
  final String? address, locality;
  final double? lat, lng;
  const Destination(this.type, {this.address, this.locality, this.lat, this.lng});
  Map<String, Object?> toJson() => {'type': type.wire, 'address': address, 'locality': locality, 'lat': lat, 'lng': lng};
  static Destination fromJson(Map<String, Object?> j) => Destination(wire(DestinationType.values, j['type']),
      address: j['address'] as String?, locality: j['locality'] as String?, lat: (j['lat'] as num?)?.toDouble(), lng: (j['lng'] as num?)?.toDouble());
}

/// Only what the tax bill and the delivery need (spec DLR-04, DLR-07).
class Billing {
  final String name, phone;
  final String? address, gstin;
  const Billing({required this.name, required this.phone, this.address, this.gstin});
  Map<String, Object?> toJson() => {'name': name, 'phone': phone, 'address': address, 'gstin': gstin};
  static Billing fromJson(Map<String, Object?> j) => Billing(name: j['name'] as String, phone: j['phone'] as String, address: j['address'] as String?, gstin: j['gstin'] as String?);
}

/// What the partner does with the tyres, worked out from service and destination.
enum Way { customerCollects, youDeliver, runnerCollects, fittedHere }

/// `PartnerOrder` in the contract: this partner's part of an order.
class PartnerOrder {
  /// The part id, used in every call. [orderNumber] is what people say aloud.
  final String id, orderNumber;

  /// The customer's whole order, which a support ticket is filed against.
  final String orderId;
  final DateTime createdAt;
  final PartStatus status;
  final bool paid;
  final ServiceType service;

  /// YYYY-MM-DD and "10:00", "12:00-15:00" or "asap".
  final String date, slot;
  final DateTime? acceptBy, readyBy;
  final bool collectCodeRequired;
  final List<OrderLine> lines;
  final int netPayablePaise, invoiceAmountPaise;
  final bool invoiceUploaded;
  final Destination destination;
  final Billing? billing;

  const PartnerOrder(
      {required this.id,
      required this.orderNumber,
      this.orderId = '',
      required this.createdAt,
      required this.status,
      required this.paid,
      required this.service,
      required this.date,
      required this.slot,
      this.acceptBy,
      this.readyBy,
      this.collectCodeRequired = false,
      required this.lines,
      required this.netPayablePaise,
      required this.invoiceAmountPaise,
      this.invoiceUploaded = false,
      required this.destination,
      this.billing});

  int get units => lines.fold(0, (a, l) => a + l.qty);

  Way get way => switch (destination.type) {
        DestinationType.collectByRunner => Way.runnerCollects,
        // With a Tyre It driver assigned, the driver takes it from the shop like a runner.
        DestinationType.deliverToCustomer => collectCodeRequired ? Way.runnerCollects : Way.youDeliver,
        DestinationType.atPartner => service == ServiceType.pickup ? Way.fittedHere : Way.customerCollects,
      };

  /// Still alive: not handed over, refused or cancelled.
  bool get open => switch (status) {
        PartStatus.fulfilled || PartStatus.completed || PartStatus.rejected || PartStatus.cancelled => false,
        _ => true,
      };
  bool get delivered => status == PartStatus.fulfilled || status == PartStatus.completed;

  /// The moment to sort by: when it must be ready, else when it came.
  DateTime get due => readyBy ?? createdAt;
  bool get sameDay => date == '${createdAt.year}-${'${createdAt.month}'.padLeft(2, '0')}-${'${createdAt.day}'.padLeft(2, '0')}';

  PartnerOrder copy({PartStatus? status, List<OrderLine>? lines, int? netPayablePaise, int? invoiceAmountPaise, bool? invoiceUploaded}) => PartnerOrder(
      id: id,
      orderNumber: orderNumber,
      orderId: orderId,
      createdAt: createdAt,
      status: status ?? this.status,
      paid: paid,
      service: service,
      date: date,
      slot: slot,
      acceptBy: acceptBy,
      readyBy: readyBy,
      collectCodeRequired: collectCodeRequired,
      lines: lines ?? this.lines,
      netPayablePaise: netPayablePaise ?? this.netPayablePaise,
      invoiceAmountPaise: invoiceAmountPaise ?? this.invoiceAmountPaise,
      invoiceUploaded: invoiceUploaded ?? this.invoiceUploaded,
      destination: destination,
      billing: billing);

  Map<String, Object?> toJson() => {
        'id': id, 'orderId': orderId, 'orderNumber': orderNumber, 'createdAt': _iso(createdAt), 'status': status.wire, 'paid': paid, 'service': service.wire, 'date': date, 'slot': slot,
        'acceptBy': _iso(acceptBy), 'readyBy': _iso(readyBy), 'collectCodeRequired': collectCodeRequired, 'lines': [for (final l in lines) l.toJson()],
        'netPayablePaise': netPayablePaise, 'invoiceAmountPaise': invoiceAmountPaise, 'invoiceUploaded': invoiceUploaded, 'destination': destination.toJson(), 'billing': billing?.toJson(),
      };

  static PartnerOrder fromJson(Map<String, Object?> j) => PartnerOrder(
      id: j['id'] as String,
      orderNumber: j['orderNumber'] as String,
      orderId: j['orderId'] as String? ?? '',
      createdAt: _time(j['createdAt']),
      status: wire(PartStatus.values, j['status']),
      paid: j['paid'] as bool,
      service: wire(ServiceType.values, j['service']),
      date: j['date'] as String,
      slot: j['slot'] as String,
      acceptBy: _timeOrNull(j['acceptBy']),
      readyBy: _timeOrNull(j['readyBy']),
      collectCodeRequired: j['collectCodeRequired'] as bool? ?? false,
      lines: jsonList(j['lines'], OrderLine.fromJson),
      netPayablePaise: _int(j['netPayablePaise']),
      invoiceAmountPaise: _int(j['invoiceAmountPaise']),
      invoiceUploaded: j['invoiceUploaded'] as bool? ?? false,
      destination: Destination.fromJson(_map(j['destination'])),
      billing: j['billing'] == null ? null : Billing.fromJson(_map(j['billing'])));
}

/// `StockItem` in the contract: this partner's offer of one product.
class StockItem {
  final String offerId, productId, sku, brandName, name, size;
  final Segment segment;
  final Condition condition;
  final ProductType type;

  /// Everything on the shelf, the [reserved] units included.
  final int onHand, reserved, damaged;
  final int netPricePaise, mrpPaise;

  /// A new net price the partner asked for, waiting for the owner.
  final int? proposedNetPricePaise;
  final bool sellAtMrp, stale;
  final OfferStatus status;
  final DateTime stockUpdatedAt;

  /// Goes up each time the count changes; a full count names the one it was made from.
  final int version;

  const StockItem(
      {required this.offerId,
      required this.productId,
      required this.sku,
      required this.brandName,
      required this.name,
      required this.size,
      required this.segment,
      this.condition = Condition.brandNew,
      this.type = ProductType.tyre,
      required this.onHand,
      this.reserved = 0,
      this.damaged = 0,
      required this.netPricePaise,
      required this.mrpPaise,
      this.proposedNetPricePaise,
      this.sellAtMrp = false,
      this.stale = false,
      this.status = OfferStatus.active,
      this.version = 0,
      required this.stockUpdatedAt});

  /// On the shelf and free to sell.
  int get free => onHand > reserved ? onHand - reserved : 0;

  StockItem copy({int? onHand, int? reserved, int? damaged, bool? sellAtMrp, bool? stale, DateTime? stockUpdatedAt, int? proposedNetPricePaise, int? version}) => StockItem(
      offerId: offerId,
      productId: productId,
      sku: sku,
      brandName: brandName,
      name: name,
      size: size,
      segment: segment,
      condition: condition,
      type: type,
      onHand: onHand ?? this.onHand,
      reserved: reserved ?? this.reserved,
      damaged: damaged ?? this.damaged,
      netPricePaise: netPricePaise,
      mrpPaise: mrpPaise,
      proposedNetPricePaise: proposedNetPricePaise ?? this.proposedNetPricePaise,
      sellAtMrp: sellAtMrp ?? this.sellAtMrp,
      stale: stale ?? this.stale,
      status: status,
      version: version ?? this.version,
      stockUpdatedAt: stockUpdatedAt ?? this.stockUpdatedAt);

  Map<String, Object?> toJson() => {
        'offerId': offerId, 'productId': productId, 'sku': sku, 'brandName': brandName, 'name': name, 'size': size, 'segment': segment.wire, 'condition': condition.wire, 'type': type.wire,
        'onHand': onHand, 'reserved': reserved, 'damaged': damaged, 'netPricePaise': netPricePaise, 'proposedNetPricePaise': proposedNetPricePaise, 'mrpPaise': mrpPaise,
        'sellAtMrp': sellAtMrp, 'status': status.wire, 'stockUpdatedAt': _iso(stockUpdatedAt), 'stale': stale, 'version': version,
      };

  static StockItem fromJson(Map<String, Object?> j) => StockItem(
      offerId: j['offerId'] as String,
      productId: j['productId'] as String,
      sku: j['sku'] as String,
      brandName: j['brandName'] as String,
      name: j['name'] as String,
      size: j['size'] as String,
      segment: wire(Segment.values, j['segment']),
      condition: wire(Condition.values, j['condition']),
      type: wire(ProductType.values, j['type']),
      onHand: _int(j['onHand']),
      reserved: _int(j['reserved']),
      damaged: _int(j['damaged']),
      version: _int(j['version']),
      netPricePaise: _int(j['netPricePaise']),
      mrpPaise: _int(j['mrpPaise']),
      proposedNetPricePaise: (j['proposedNetPricePaise'] as num?)?.toInt(),
      sellAtMrp: j['sellAtMrp'] as bool? ?? false,
      stale: j['stale'] as bool? ?? false,
      status: wire(OfferStatus.values, j['status']),
      stockUpdatedAt: _time(j['stockUpdatedAt']));
}

/// A product the partner may start to offer.
class CatalogItem {
  final String productId, sku, name, size, brandName;
  final int mrpPaise;
  final bool offered;
  final Condition condition;
  final ProductType type;
  const CatalogItem(
      {required this.productId,
      required this.sku,
      required this.name,
      required this.size,
      required this.brandName,
      required this.mrpPaise,
      this.offered = false,
      this.condition = Condition.brandNew,
      this.type = ProductType.tyre});
  static CatalogItem fromJson(Map<String, Object?> j) => CatalogItem(
      productId: j['productId'] as String,
      sku: j['sku'] as String,
      name: j['name'] as String,
      size: j['size'] as String,
      brandName: j['brandName'] as String,
      mrpPaise: _int(j['mrpPaise']),
      offered: j['offered'] as bool? ?? false,
      condition: wire(Condition.values, j['condition']),
      type: wire(ProductType.values, j['type']));
}

/// `PartnerProfile` in the contract.
class PartnerProfile {
  final String id, legalName, phone, address, locality, openHours;
  final PartnerStatus status;
  final String? gstin, payoutAccountMasked, whatsapp;
  final bool payoutReady;
  final List<String> brands;
  final int slaMinutes;
  const PartnerProfile(
      {required this.id,
      required this.legalName,
      required this.status,
      this.gstin,
      required this.phone,
      required this.address,
      required this.locality,
      required this.openHours,
      required this.payoutReady,
      this.payoutAccountMasked,
      this.whatsapp,
      required this.brands,
      required this.slaMinutes});
  Map<String, Object?> toJson() => {
        'id': id, 'legalName': legalName, 'status': status.wire, 'gstin': gstin, 'phone': phone, 'address': address, 'locality': locality, 'openHours': openHours,
        'payoutReady': payoutReady, 'payoutAccountMasked': payoutAccountMasked, 'whatsapp': whatsapp, 'brands': brands, 'slaMinutes': slaMinutes,
      };
  static PartnerProfile fromJson(Map<String, Object?> j) => PartnerProfile(
      id: j['id'] as String,
      legalName: j['legalName'] as String,
      status: wire(PartnerStatus.values, j['status']),
      gstin: j['gstin'] as String?,
      phone: j['phone'] as String,
      address: j['address'] as String,
      locality: j['locality'] as String,
      openHours: j['openHours'] as String,
      payoutReady: j['payoutReady'] as bool? ?? false,
      payoutAccountMasked: j['payoutAccountMasked'] as String?,
      whatsapp: j['whatsapp'] as String?,
      brands: [for (final b in (j['brands'] as List?) ?? const []) '$b'],
      slaMinutes: _int(j['slaMinutes']));
}

/// `PartnerEvent`: something that happened. Some must be acknowledged.
class PartnerEvent {
  final String id, message;
  final DateTime at;
  final EventKind kind;
  final String? partId, orderNumber;
  final bool needsAck;
  final DateTime? ackedAt;
  const PartnerEvent({required this.id, required this.at, required this.kind, this.partId, this.orderNumber, required this.message, required this.needsAck, this.ackedAt});

  /// A change the partner has to see before going on. A stock check is answered on the order itself.
  bool get unseen => needsAck && ackedAt == null && (kind == EventKind.orderChanged || kind == EventKind.orderCancelled || kind == EventKind.changeRequest);

  PartnerEvent acked(DateTime when) => PartnerEvent(id: id, at: at, kind: kind, partId: partId, orderNumber: orderNumber, message: message, needsAck: needsAck, ackedAt: when);
  Map<String, Object?> toJson() => {'id': id, 'at': _iso(at), 'kind': kind.wire, 'partId': partId, 'orderNumber': orderNumber, 'message': message, 'needsAck': needsAck, 'ackedAt': _iso(ackedAt)};
  static PartnerEvent fromJson(Map<String, Object?> j) => PartnerEvent(
      id: j['id'] as String,
      at: _time(j['at']),
      kind: wire(EventKind.values, j['kind']),
      partId: j['partId'] as String?,
      orderNumber: j['orderNumber'] as String?,
      message: j['message'] as String,
      needsAck: j['needsAck'] as bool,
      ackedAt: _timeOrNull(j['ackedAt']));
}

/// One payout for one part of an order.
class Settlement {
  final String id, partId, orderNumber;
  final int netPaise, adjustmentPaise;
  final SettlementStatus status;
  final DateTime createdAt;
  final DateTime? settledAt;
  final String? reference;

  /// 'YYYY-MM-DD' the money should reach the bank.
  final String? expectedOn;

  /// Why it is waiting, and the server's own words for a reason this app does not know.
  final String? holdReason, holdText;
  const Settlement(
      {required this.id,
      required this.partId,
      required this.orderNumber,
      required this.netPaise,
      this.adjustmentPaise = 0,
      required this.status,
      required this.createdAt,
      this.settledAt,
      this.reference,
      this.expectedOn,
      this.holdReason,
      this.holdText});

  int get amountPaise => netPaise + adjustmentPaise;

  /// Still to reach the bank.
  bool get coming => status == SettlementStatus.pending || status == SettlementStatus.processing;

  Map<String, Object?> toJson() => {
        'id': id, 'partId': partId, 'orderNumber': orderNumber, 'netPaise': netPaise, 'adjustmentPaise': adjustmentPaise, 'amountPaise': amountPaise,
        'status': status.wire, 'createdAt': _iso(createdAt), 'settledAt': _iso(settledAt), 'reference': reference,
        'expectedOn': expectedOn, 'holdReason': holdReason, 'holdText': holdText,
      };
  static Settlement fromJson(Map<String, Object?> j) => Settlement(
      id: j['id'] as String,
      partId: j['partId'] as String,
      orderNumber: j['orderNumber'] as String,
      netPaise: _int(j['netPaise']),
      adjustmentPaise: _int(j['adjustmentPaise']),
      status: wire(SettlementStatus.values, j['status']),
      createdAt: _time(j['createdAt']),
      settledAt: _timeOrNull(j['settledAt']),
      reference: j['reference'] as String?,
      expectedOn: j['expectedOn'] as String?,
      holdReason: j['holdReason'] as String?,
      holdText: j['holdText'] as String?);
}

class TicketMessage {
  final DateTime at;

  /// 'you' or 'support'.
  final String from, body;
  const TicketMessage(this.at, this.from, this.body);
  Map<String, Object?> toJson() => {'at': _iso(at), 'from': from, 'body': body};
  static TicketMessage fromJson(Map<String, Object?> j) => TicketMessage(_time(j['at']), j['from'] as String, j['body'] as String);
}

class Ticket {
  final String id, number, topic, status;
  final DateTime createdAt;
  final List<TicketMessage> messages;
  const Ticket({required this.id, required this.number, required this.topic, required this.status, required this.createdAt, required this.messages});
  Map<String, Object?> toJson() => {'id': id, 'number': number, 'topic': topic, 'status': status, 'createdAt': _iso(createdAt), 'messages': [for (final m in messages) m.toJson()]};
  static Ticket fromJson(Map<String, Object?> j) => Ticket(
      id: j['id'] as String,
      number: j['number'] as String,
      topic: j['topic'] as String,
      status: j['status'] as String,
      createdAt: _time(j['createdAt']),
      messages: jsonList(j['messages'], TicketMessage.fromJson));
}

/// The parts of `GET /v1/config` the partner app shows.
class AppConfig {
  final String supportPhone, whatsappNumber;

  /// The oldest version of this app the server still serves, and where the newer one is.
  final String minVersion;
  final String? updateUrl;
  const AppConfig({this.supportPhone = '', this.whatsappNumber = '', this.minVersion = '', this.updateUrl});
  Map<String, Object?> toJson() => {
        'supportPhone': supportPhone,
        'whatsappNumber': whatsappNumber,
        'vendorApp': {'minVersion': minVersion, 'updateUrl': updateUrl}
      };
  static AppConfig fromJson(Map<String, Object?> j) {
    final app = j['vendorApp'] as Map? ?? const {};
    return AppConfig(
        supportPhone: j['supportPhone'] as String? ?? '',
        whatsappNumber: j['whatsappNumber'] as String? ?? '',
        minVersion: app['minVersion'] as String? ?? '',
        updateUrl: app['updateUrl'] as String?);
  }
}

enum ChangeType implements Wire {
  returned('return'),
  replacement('replacement'),
  sizeExchange('size_exchange');

  const ChangeType(this.wire);
  @override
  final String wire;
}

enum ChangeStatus implements Wire {
  requested('requested'),
  approved('approved'),
  rejected('rejected'),
  completed('completed');

  const ChangeStatus(this.wire);
  @override
  final String wire;
}

/// The old tyre that came back.
enum ReturnCondition implements Wire {
  good('good'),
  damaged('damaged'),
  unusable('unusable');

  const ReturnCondition(this.wire);
  @override
  final String wire;
}

/// `PartnerChange` in the contract: a return, replacement or size exchange on
/// this partner's tyres.
class ChangeRequest {
  final String id, orderNumber, partId, reason, name, size;
  final ChangeType type;
  final ChangeStatus status;
  final int qty;

  /// The tyre the customer gets instead, on a replacement or size exchange.
  final String? newName, newSize;
  final ReturnCondition? received;
  const ChangeRequest(
      {required this.id,
      required this.orderNumber,
      required this.partId,
      required this.type,
      required this.status,
      this.reason = '',
      required this.name,
      required this.size,
      required this.qty,
      this.newName,
      this.newSize,
      this.received});

  /// The dealer has something to do: take the old tyre back.
  bool get waiting => status == ChangeStatus.approved && received == null;

  ChangeRequest got(ReturnCondition c) => ChangeRequest(
      id: id, orderNumber: orderNumber, partId: partId, type: type, status: status, reason: reason, name: name, size: size, qty: qty, newName: newName, newSize: newSize, received: c);

  Map<String, Object?> toJson() => {
        'id': id,
        'orderNumber': orderNumber,
        'subOrderId': partId,
        'type': type.wire,
        'status': status.wire,
        'reason': reason,
        'item': {'name': name, 'size': size, 'qty': qty},
        'replaceWith': newName == null ? null : {'name': newName, 'size': newSize},
        'received': received == null ? null : {'condition': received!.wire},
      };

  static ChangeRequest fromJson(Map<String, Object?> j) {
    final item = _map(j['item']);
    final next = j['replaceWith'] == null ? null : _map(j['replaceWith']);
    return ChangeRequest(
        id: j['id'] as String,
        orderNumber: j['orderNumber'] as String,
        partId: j['subOrderId'] as String,
        type: wire(ChangeType.values, j['type']),
        status: wire(ChangeStatus.values, j['status']),
        reason: j['reason'] as String? ?? '',
        name: item['name'] as String,
        size: item['size'] as String,
        qty: _int(item['qty']),
        newName: next?['name'] as String?,
        newSize: next?['size'] as String?,
        received: j['received'] == null ? null : wire(ReturnCondition.values, _map(j['received'])['condition']));
  }
}

/// Why the shop is, or is not, taking orders right now.
enum ShopState implements Wire {
  open('open'),
  paused('paused'),
  holiday('holiday'),
  closedDay('closed_day'),
  outsideHours('outside_hours');

  const ShopState(this.wire);
  @override
  final String wire;
}

/// One weekday's hours. [day] 0 is Sunday; times are 'HH:mm', India time.
class DayHours {
  final int day;
  final bool open;
  final String from, to;
  const DayHours({required this.day, this.open = true, this.from = '09:00', this.to = '19:00'});

  DayHours copy({bool? open, String? from, String? to}) => DayHours(day: day, open: open ?? this.open, from: from ?? this.from, to: to ?? this.to);

  Map<String, Object?> toJson() => {'day': day, 'open': open, 'from': from, 'to': to};
  static DayHours fromJson(Map<String, Object?> j) => DayHours(day: _int(j['day']), open: j['open'] as bool, from: j['from'] as String, to: j['to'] as String);
}

class Holiday {
  /// 'YYYY-MM-DD'.
  final String date;
  final String? note;
  const Holiday(this.date, [this.note]);
  Map<String, Object?> toJson() => {'date': date, 'note': ?note};
  static Holiday fromJson(Map<String, Object?> j) => Holiday(j['date'] as String, j['note'] as String?);
}

/// `ShopAvailability` in the contract.
class Availability {
  final bool openNow;
  final ShopState reason;
  final DateTime? nextOpenAt, pausedUntil;
  final List<DayHours> week;
  final List<Holiday> holidays;
  const Availability({this.openNow = true, this.reason = ShopState.open, this.nextOpenAt, this.pausedUntil, this.week = const [], this.holidays = const []});

  Map<String, Object?> toJson() => {
        'openNow': openNow,
        'reason': reason.wire,
        'nextOpenAt': _iso(nextOpenAt),
        'pausedUntil': _iso(pausedUntil),
        'week': [for (final d in week) d.toJson()],
        'holidays': [for (final h in holidays) h.toJson()],
      };

  static Availability fromJson(Map<String, Object?> j) => Availability(
      openNow: j['openNow'] as bool,
      reason: wire(ShopState.values, j['reason']),
      nextOpenAt: _timeOrNull(j['nextOpenAt']),
      pausedUntil: _timeOrNull(j['pausedUntil']),
      week: jsonList(j['week'], DayHours.fromJson),
      holidays: jsonList(j['holidays'], Holiday.fromJson));
}

/// 'YYYY-MM-DD', as the contract writes a day.
String dateKey(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

enum JobStatus implements Wire {
  scheduled('scheduled'),
  checkedIn('checked_in'),
  awaitingApproval('awaiting_approval'),
  inProgress('in_progress'),
  completed('completed'),
  cancelled('cancelled');

  const JobStatus(this.wire);
  @override
  final String wire;
}

/// The one thing to do now on a booking. [none] stands for null.
enum JobNext implements Wire {
  none(''),
  acceptOrder('accept_order'),
  markReady('mark_ready'),
  addInvoice('add_invoice'),
  waitForTyres('wait_for_tyres'),
  checkIn('check_in'),
  start('start'),
  waitForApproval('wait_for_approval'),
  checkFitment('check_fitment'),
  finish('finish');

  const JobNext(this.wire);
  @override
  final String wire;
}

/// A tyre to be fitted. Who supplies one that is not [yours] is never said.
class JobTyre {
  final String name, size, state;
  final int qty;
  final bool yours;
  const JobTyre({required this.name, required this.size, required this.qty, this.yours = true, this.state = 'ready'});
  bool get here => state == 'arrived' || state == 'ready' || state == 'fitted';
  Map<String, Object?> toJson() => {'name': name, 'size': size, 'qty': qty, 'yours': yours, 'state': state, 'type': 'tyre'};
  static JobTyre fromJson(Map<String, Object?> j) => JobTyre(name: j['name'] as String, size: j['size'] as String, qty: _int(j['qty']), yours: j['yours'] as bool, state: j['state'] as String);
}

/// `PartnerJob` in the contract: a vehicle booked at this shop.
class Job {
  final String id, date, slot;
  final String? partId, orderNumber, customerName, customerPhone, vehicle;
  final JobStatus status;
  final JobNext next;
  final List<JobTyre> tyres;

  /// Extra work as 'name' lines.
  final List<String> work;
  final bool fitmentVerified, needsCustomerCode;
  const Job(
      {required this.id,
      required this.date,
      required this.slot,
      this.partId,
      this.orderNumber,
      this.customerName,
      this.customerPhone,
      this.vehicle,
      this.status = JobStatus.scheduled,
      this.next = JobNext.checkIn,
      this.tyres = const [],
      this.work = const [],
      this.fitmentVerified = false,
      this.needsCustomerCode = false});

  bool get open => status != JobStatus.completed && status != JobStatus.cancelled;

  /// Work to do at the vehicle. The order's own steps are on the order's card.
  bool get atVehicle => open && const [JobNext.checkIn, JobNext.start, JobNext.checkFitment, JobNext.finish, JobNext.waitForTyres, JobNext.waitForApproval].contains(next);

  Job copy({JobStatus? status, JobNext? next, bool? fitmentVerified}) => Job(
      id: id,
      date: date,
      slot: slot,
      partId: partId,
      orderNumber: orderNumber,
      customerName: customerName,
      customerPhone: customerPhone,
      vehicle: vehicle,
      status: status ?? this.status,
      next: next ?? this.next,
      tyres: tyres,
      work: work,
      fitmentVerified: fitmentVerified ?? this.fitmentVerified,
      needsCustomerCode: needsCustomerCode);

  Map<String, Object?> toJson() => {
        'id': id,
        'date': date,
        'slot': slot,
        'partId': partId,
        'orderNumber': orderNumber,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'vehicle': vehicle,
        'status': status.wire,
        'next': next == JobNext.none ? null : next.wire,
        'tyres': [for (final t in tyres) t.toJson()],
        'work': [for (final w in work) {'name': w}],
        'fitmentVerified': fitmentVerified,
        'needsCustomerCode': needsCustomerCode,
      };

  static Job fromJson(Map<String, Object?> j) => Job(
      id: j['id'] as String,
      date: j['date'] as String,
      slot: j['slot'] as String,
      partId: j['partId'] as String?,
      orderNumber: j['orderNumber'] as String?,
      customerName: j['customerName'] as String?,
      customerPhone: j['customerPhone'] as String?,
      vehicle: j['vehicle'] as String?,
      status: wire(JobStatus.values, j['status']),
      next: wire(JobNext.values, j['next']),
      tyres: jsonList(j['tyres'], JobTyre.fromJson),
      work: [for (final w in (j['work'] as List?) ?? const []) '${(w as Map)['name']}'],
      fitmentVerified: j['fitmentVerified'] as bool? ?? false,
      needsCustomerCode: j['needsCustomerCode'] as bool? ?? false);
}

/// What the shop's generated bills carry (`BillSetup`).
class BillSetup {
  final bool ready, eInvoiceApplies, compositionScheme;
  final String legalName, address;
  final String? gstin, stateName, tradeName, prefix, nextNumber, terms, signatureFileId, stampFileId;
  const BillSetup(
      {this.ready = false,
      this.legalName = '',
      this.address = '',
      this.gstin,
      this.stateName,
      this.tradeName,
      this.prefix,
      this.nextNumber,
      this.terms,
      this.signatureFileId,
      this.stampFileId,
      this.eInvoiceApplies = false,
      this.compositionScheme = false});

  Map<String, Object?> toJson() => {
        'ready': ready,
        'legalName': legalName,
        'address': address,
        'gstin': gstin,
        'stateName': stateName,
        'tradeName': tradeName,
        'prefix': prefix,
        'nextNumber': nextNumber,
        'terms': terms,
        'signatureFileId': signatureFileId,
        'stampFileId': stampFileId,
        'eInvoiceApplies': eInvoiceApplies,
        'compositionScheme': compositionScheme,
      };

  static BillSetup fromJson(Map<String, Object?> j) => BillSetup(
      ready: j['ready'] as bool? ?? false,
      legalName: j['legalName'] as String? ?? '',
      address: j['address'] as String? ?? '',
      gstin: j['gstin'] as String?,
      stateName: j['stateName'] as String?,
      tradeName: j['tradeName'] as String?,
      prefix: j['prefix'] as String?,
      nextNumber: j['nextNumber'] as String?,
      terms: j['terms'] as String?,
      signatureFileId: j['signatureFileId'] as String?,
      stampFileId: j['stampFileId'] as String?,
      eInvoiceApplies: j['eInvoiceApplies'] as bool? ?? false,
      compositionScheme: j['compositionScheme'] as bool? ?? false);
}

class BillLine {
  final String name, hsn;
  final int qty, totalPaise;
  final num ratePercent;
  const BillLine({required this.name, required this.hsn, required this.qty, required this.ratePercent, required this.totalPaise});
  static BillLine fromJson(Map<String, Object?> j) =>
      BillLine(name: j['name'] as String, hsn: j['hsn'] as String, qty: _int(j['qty']), ratePercent: j['ratePercent'] as num, totalPaise: _int(j['totalPaise']));
}

/// The bill for this shop's part of an order: what it will say, or what was made.
class OrderBill {
  final bool issued, canIssue;
  final String? number, url;

  /// Why it cannot be made: code and the server's words.
  final Map<String, String> blockers;
  final String buyerName;
  final String? buyerAddress, buyerGstin;
  final List<BillLine> lines;
  final int gstPaise, totalPaise;
  const OrderBill(
      {this.issued = false,
      this.canIssue = false,
      this.number,
      this.url,
      this.blockers = const {},
      this.buyerName = '',
      this.buyerAddress,
      this.buyerGstin,
      this.lines = const [],
      this.gstPaise = 0,
      this.totalPaise = 0});

  static OrderBill fromJson(Map<String, Object?> j) {
    final buyer = j['buyer'] as Map, totals = j['totals'] as Map;
    return OrderBill(
        issued: j['issued'] as bool,
        canIssue: j['canIssue'] as bool,
        number: j['number'] as String?,
        url: j['url'] as String?,
        blockers: {for (final b in j['blockers'] as List) '${(b as Map)['code']}': '${b['text']}'},
        buyerName: buyer['name'] as String? ?? '',
        buyerAddress: buyer['address'] as String?,
        buyerGstin: buyer['gstin'] as String?,
        lines: jsonList(j['lines'], BillLine.fromJson),
        gstPaise: _int(totals['cgstPaise']) + _int(totals['sgstPaise']) + _int(totals['igstPaise']),
        totalPaise: _int(totals['totalPaise']));
  }
}

/// The shape and check digit of a GSTIN, as the server tests them.
bool validGstin(String g) {
  const code = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  if (!RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$').hasMatch(g)) return false;
  var sum = 0;
  for (var i = 0; i < 14; i++) {
    final product = code.indexOf(g[i]) * (i.isEven ? 1 : 2);
    sum += product ~/ 36 + product % 36;
  }
  return code[(36 - sum % 36) % 36] == g[14];
}

/// Someone who can sign in for this shop.
class Helper {
  final String id, phone;
  final String? name;
  final bool owner, you;
  const Helper({required this.id, required this.phone, this.name, this.owner = false, this.you = false});
  static Helper fromJson(Map<String, Object?> j) =>
      Helper(id: j['id'] as String, phone: j['phone'] as String, name: j['name'] as String?, owner: j['role'] == 'dealer', you: j['you'] as bool? ?? false);
  Map<String, Object?> toJson() => {'id': id, 'phone': phone, 'name': name, 'role': owner ? 'dealer' : 'helper', 'you': you};
}

/// Tyres sold across the shop's own counter.
class CounterSale {
  final String id;
  final DateTime at;
  final String? by;
  final List<({String offerId, String name, String size, int qty})> items;
  final bool undone, canUndo;

  /// The shelf now holds less than orders are waiting for.
  final bool shortForOrders;
  const CounterSale({required this.id, required this.at, this.by, required this.items, this.undone = false, this.canUndo = true, this.shortForOrders = false});

  static CounterSale fromJson(Map<String, Object?> j) => CounterSale(
      id: j['id'] as String,
      at: DateTime.parse(j['at'] as String).toLocal(),
      by: j['by'] as String?,
      items: jsonList(j['items'], (i) => (offerId: i['offerId'] as String, name: i['name'] as String, size: i['size'] as String, qty: _int(i['qty']))),
      undone: j['undone'] as bool? ?? false,
      canUndo: j['canUndo'] as bool? ?? false,
      shortForOrders: j['shortForOrders'] as bool? ?? false);

  Map<String, Object?> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'by': by,
        'items': [for (final i in items) {'offerId': i.offerId, 'name': i.name, 'size': i.size, 'qty': i.qty}],
        'undone': undone,
        'canUndo': canUndo,
        'shortForOrders': shortForOrders,
      };
}

/// One thing worth telling a dealer, as a code the app words itself.
class Insight {
  final String code, tone, text;
  final Map<String, Object?> values;
  const Insight(this.code, {this.tone = 'info', this.text = '', this.values = const {}});
  static Insight fromJson(Map<String, Object?> j) =>
      Insight(j['code'] as String, tone: j['tone'] as String, text: j['text'] as String? ?? '', values: ((j['values'] as Map?) ?? const {}).cast());
}

/// The shop's own numbers; no money in them.
class ShopNumbers {
  final int days;
  final List<Insight> sentences;
  final List<({String name, String size, int sold})> topSellers;
  final List<({String name, String size, int free})> runningOut;
  final List<({String name, String size, int waiting, int refused})> missed;
  const ShopNumbers({this.days = 30, this.sentences = const [], this.topSellers = const [], this.runningOut = const [], this.missed = const []});
  static ShopNumbers fromJson(Map<String, Object?> j) => ShopNumbers(
      days: _int(j['days']),
      sentences: jsonList(j['sentences'], Insight.fromJson),
      topSellers: jsonList(j['topSellers'], (i) => (name: i['name'] as String, size: i['size'] as String, sold: _int(i['sold']))),
      runningOut: jsonList(j['runningOut'], (i) => (name: i['name'] as String, size: i['size'] as String, free: _int(i['free']))),
      missed: jsonList(j['missed'], (i) => (name: i['name'] as String, size: i['size'] as String, waiting: _int(i['waiting']), refused: _int(i['refused']))));
}

/// WhatsApp messages for new orders. [delivery] is 'live', 'simulated' or 'off'.
class AlertSettings {
  final bool whatsapp;
  final String? number;
  final String delivery;
  const AlertSettings({this.whatsapp = false, this.number, this.delivery = 'simulated'});
  Map<String, Object?> toJson() => {'whatsapp': whatsapp, 'number': number, 'delivery': delivery};
  static AlertSettings fromJson(Map<String, Object?> j) =>
      AlertSettings(whatsapp: j['whatsapp'] as bool? ?? false, number: j['number'] as String?, delivery: j['delivery'] as String? ?? 'off');
}

/// The kinds of damage the contract knows, in the order they are offered.
const claimDamage = ['manufacturing_defect', 'bulge', 'sidewall_cut', 'crack', 'tread_separation', 'uneven_wear', 'bead_damage', 'other'];

/// A tyre sent to Tyre It for a warranty decision.
class Claim {
  final String id, number, status, tyreName, damage;
  final DateTime at;
  final String? weekCode, officeNote, customerName;
  const Claim(
      {required this.id, required this.number, required this.at, required this.status, required this.tyreName, required this.damage, this.weekCode, this.officeNote, this.customerName});
  Map<String, Object?> toJson() =>
      {'id': id, 'number': number, 'at': at.toIso8601String(), 'status': status, 'tyreName': tyreName, 'damage': damage, 'weekCode': weekCode, 'officeNote': officeNote, 'customerName': customerName};
  static Claim fromJson(Map<String, Object?> j) => Claim(
      id: j['id'] as String,
      number: j['number'] as String,
      at: DateTime.parse(j['at'] as String).toLocal(),
      status: j['status'] as String,
      tyreName: j['tyreName'] as String,
      damage: j['damage'] as String,
      weekCode: j['weekCode'] as String?,
      officeNote: j['officeNote'] as String?,
      customerName: j['customerName'] as String?);
}
