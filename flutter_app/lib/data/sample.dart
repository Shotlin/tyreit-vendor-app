import 'dart:convert';
import 'dart:typed_data';
import 'models.dart';

/// Sample data only. Names, sizes, prices and codes are made up until the
/// client gives the real catalogue and rates. The phone is the CEAT partner of
/// the backend's development data, so the same number works against it.
const demoPhone = '+919000000102';
const demoCode = '246810';
const demoPerson = 'Ramesh Gupta';

const samplePartner = PartnerProfile(
  id: 'partner-ceat',
  legalName: 'Gupta Tyre House',
  status: PartnerStatus.active,
  gstin: '09ABCDE1234F1ZY (sample)',
  phone: '0510 244 1100',
  address: 'Gwalior Road, near Sipri Bazar, Jhansi 284003',
  locality: 'Sipri Bazar',
  openHours: '09:00-20:00',
  payoutReady: true,
  payoutAccountMasked: '••••4821',
  brands: ['ceat'],
  slaMinutes: 15,
);

/// Name, size, segment, M.R.P., customer price and net in rupees, free on the
/// shelf, days since the count was checked.
class Product {
  final String sku, name, size;
  final Segment segment;
  final int mrp, price, net, free, days;
  final ProductType type;
  final Condition condition;
  const Product(this.sku, this.name, this.size, this.segment, this.mrp, this.price, this.net, this.free, this.days, {this.type = ProductType.tyre, this.condition = Condition.brandNew});

  StockItem item(DateTime now, {int reserved = 0, int damaged = 0, OfferStatus status = OfferStatus.active}) => StockItem(
      offerId: 'offer-$sku',
      productId: 'product-$sku',
      sku: sku,
      brandName: 'CEAT',
      name: name,
      size: size,
      segment: segment,
      condition: condition,
      type: type,
      onHand: free + reserved,
      reserved: reserved,
      damaged: damaged,
      netPricePaise: net * 100,
      mrpPaise: mrp * 100,
      status: status,
      stale: days > 3,
      stockUpdatedAt: now.subtract(Duration(days: days, hours: 2)));

  OrderLine line(int qty) => OrderLine(sku: sku, name: 'CEAT $name', size: size, type: type, qty: qty, unitNetPaise: net * 100, unitPricePaise: price * 100);
}

const products = <Product>[
  Product('CEAT-18565R15', 'Milaze X3', '185/65 R15', Segment.passengerCar, 5400, 4599, 4200, 8, 0),
  Product('CEAT-16580R14', 'Milaze X3', '165/80 R14', Segment.passengerCar, 4550, 3899, 3560, 12, 0),
  Product('CEAT-19555R16', 'SecuraDrive', '195/55 R16', Segment.passengerCar, 6800, 5799, 5300, 2, 5),
  Product('CEAT-10080-17', 'Zoom Rad', '100/80-17', Segment.twoWheeler, 2650, 2249, 2050, 6, 1),
  Product('CEAT-27518', 'Gripp X3', '2.75-18', Segment.twoWheeler, 1750, 1499, 1360, 10, 5),
  Product('CEAT-4008-3W', 'Buland Auto', '4.00-8', Segment.threeWheeler, 1500, 1299, 1180, 6, 1),
  Product('CEAT-145R12', 'Buland Mile', '145 R12 LT', Segment.scv, 3600, 3099, 2830, 5, 6),
  Product('CEAT-75016', 'Winmile LT', '7.50-16', Segment.lcv, 9800, 8499, 7800, 4, 1),
  Product('CEAT-100020', 'Winsuper X3', '10.00-20', Segment.hcv, 23500, 20999, 19600, 6, 0),
  Product('CEAT-13628', 'Vardhan', '13.6-28', Segment.tractor, 21500, 18999, 17600, 2, 2),
  Product('CEAT-17525', 'Loadpro', '17.5-25', Segment.otr, 52000, 46999, 43800, 1, 9),
  Product('CEAT-TUBE-27518', 'Tube', '2.75-18', Segment.twoWheeler, 420, 349, 300, 20, 4, type: ProductType.tube),
  Product('CEAT-TUBE-100020', 'Tube', '10.00-20', Segment.hcv, 1950, 1699, 1520, 9, 1, type: ProductType.tube),
  Product('CEAT-RT-100020', 'Retread lug', '10.00-20', Segment.hcv, 9800, 8499, 7600, 3, 2, condition: Condition.retread),
  Product('CEAT-RF-16580R14', 'Refurbished touring', '165/80 R14', Segment.passengerCar, 2600, 1999, 1700, 0, 2, condition: Condition.refurbished),
];

/// Products of the brand this partner does not offer yet.
const extraProducts = <Product>[
  Product('CEAT-20555R16', 'SecuraDrive', '205/55 R16', Segment.passengerCar, 7400, 6299, 5750, 0, 0),
  Product('CEAT-9010010', 'Zoom', '90/100-10', Segment.twoWheeler, 1650, 1399, 1270, 0, 0),
  Product('CEAT-82516', 'Winmile', '8.25-16', Segment.lcv, 12600, 10999, 10150, 0, 0),
];

Product productBySku(String sku) => [...products, ...extraProducts].firstWhere((p) => p.sku == sku);

const _held = {'CEAT-18565R15': 4, 'CEAT-10080-17': 2, 'CEAT-TUBE-27518': 1, 'CEAT-27518': 1};

List<StockItem> sampleStock(DateTime now) => [for (final p in products) p.item(now, reserved: _held[p.sku] ?? 0, damaged: p.sku == 'CEAT-16580R14' ? 1 : 0)];

String ymd(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
String _hm(DateTime d) => '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';

const buyerAsha = Billing(name: 'Asha Verma', phone: '+919839000001', address: '12 Civil Lines, Jhansi 284001');
const buyerImran = Billing(name: 'Imran Khan', phone: '+919839011223', address: 'House 7, Nagra, near water tank, Jhansi 284003');
const buyerSunil = Billing(name: 'Sunil Yadav', phone: '+919839000003', address: 'Raksa Road, Jhansi 284128');
const buyerFleet = Billing(name: 'Bundelkhand Transport Co.', phone: '+919839000004', address: 'Transport Nagar, Jhansi 284001');

const toShop = Destination(DestinationType.atPartner);
const byRunner = Destination(DestinationType.collectByRunner);
const toImran = Destination(DestinationType.deliverToCustomer, address: 'House 7, Nagra, near water tank, Jhansi 284003', locality: 'Nagra', lat: 25.47, lng: 78.553);

PartnerOrder sampleOrder(String number, DateTime now, List<OrderLine> lines, Destination destination, PartStatus status, Billing buyer,
    {ServiceType service = ServiceType.partner, Duration age = Duration.zero, Duration ready = const Duration(hours: 3), bool invoiceUploaded = false, bool collectCode = false}) {
  final created = now.subtract(age);
  final paid = status != PartStatus.awaitingConfirmation && status != PartStatus.reserved;
  return PartnerOrder(
      id: 'part-${number.toLowerCase()}',
      orderNumber: number,
      orderId: 'order-${number.toLowerCase()}',
      createdAt: created,
      status: status,
      paid: paid,
      service: service,
      date: ymd(created.add(ready)),
      slot: _hm(created.add(ready)),
      acceptBy: paid ? created.add(const Duration(minutes: 15)) : null,
      readyBy: paid ? created.add(ready) : null,
      collectCodeRequired: collectCode,
      lines: lines,
      netPayablePaise: lines.fold(0, (a, l) => a + l.unitNetPaise * l.qty),
      invoiceAmountPaise: lines.fold(0, (a, l) => a + l.unitPricePaise * l.qty),
      invoiceUploaded: invoiceUploaded,
      destination: destination,
      billing: paid ? buyer : null);
}

/// The codes the customers and runners of the sample orders will say.
const sampleCodes = {'part-ti-2041': '7314', 'part-ti-2038': '5926', 'part-ti-2035': '4821'};

List<PartnerOrder> sampleOrders(DateTime now) => [
      sampleOrder('TI-2041', now, [productBySku('CEAT-18565R15').line(4)], toShop, PartStatus.placed, buyerAsha),
      sampleOrder('TI-2038', now, [productBySku('CEAT-10080-17').line(2)], toImran, PartStatus.accepted, buyerImran,
          service: ServiceType.delivery, age: const Duration(minutes: 40), ready: const Duration(hours: 2)),
      sampleOrder('TI-2035', now, [productBySku('CEAT-TUBE-27518').line(1), productBySku('CEAT-27518').line(1)], byRunner, PartStatus.ready, buyerSunil,
          age: const Duration(hours: 2), ready: const Duration(hours: 3), invoiceUploaded: true, collectCode: true),
      sampleOrder('TI-2030', now, [productBySku('CEAT-100020').line(2)], toShop, PartStatus.completed, buyerFleet, age: const Duration(days: 1), invoiceUploaded: true),
      sampleOrder('TI-2022', now, [productBySku('CEAT-16580R14').line(4)], byRunner, PartStatus.completed, buyerAsha, age: const Duration(days: 4), invoiceUploaded: true),
    ];

List<Settlement> sampleSettlements(DateTime now) => [
      Settlement(id: 'set-2030', partId: 'part-ti-2030', orderNumber: 'TI-2030', netPaise: productBySku('CEAT-100020').net * 200, status: SettlementStatus.pending, createdAt: now.subtract(const Duration(hours: 20))),
      Settlement(
          id: 'set-2022',
          partId: 'part-ti-2022',
          orderNumber: 'TI-2022',
          netPaise: productBySku('CEAT-16580R14').net * 400,
          adjustmentPaise: -14240,
          status: SettlementStatus.settled,
          createdAt: now.subtract(const Duration(days: 4)),
          settledAt: now.subtract(const Duration(days: 2)),
          reference: 'UTR-SAMPLE-20481'),
    ];

final sampleAvailability = Availability(week: [for (var d = 0; d < 7; d++) DayHours(day: d, from: '00:00', to: '23:59')]);

/// The code the sample customer says when the fitting is done.
const sampleJobCode = '3690';

/// A car booked for fitting this afternoon, with tyres another shop supplies.
List<Job> sampleJobs(DateTime now) => [
      Job(
          id: 'job-1',
          date: dateKey(now),
          slot: '15:00',
          customerName: 'Anil Verma',
          customerPhone: '+919000000204',
          vehicle: 'UP93 AB 1234 · Maruti Swift',
          tyres: const [JobTyre(name: 'CEAT SecuraDrive', size: '165/80 R14', qty: 2, yours: false, state: 'arrived')],
          work: const ['Wheel balancing'],
          needsCustomerCode: true),
    ];

/// A GSTIN of the right shape with a right check digit, belonging to nobody.
const sampleGstin = '09ABCDE1234F1ZY';

/// A one-page PDF of plain lines, so the sample server has a bill to share.
Uint8List samplePdf(List<String> lines) {
  String plain(String s) => s.replaceAll(RegExp(r'[^\x20-\x7e]'), '?').replaceAllMapped(RegExp(r'[()\\]'), (m) => '\\${m[0]}');
  final text = [for (var i = 0; i < lines.length; i++) 'BT /F1 ${i == 0 ? 16 : 11} Tf 40 ${800 - i * 22} Td (${plain(lines[i])}) Tj ET'].join('\n');
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${text.length} >>\nstream\n$text\nendstream',
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final at = <int>[];
  for (var i = 0; i < objects.length; i++) {
    at.add(out.length);
    out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final table = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final a in at) {
    out.write('${'$a'.padLeft(10, '0')} 00000 n \n');
  }
  out.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$table\n%%EOF\n');
  return Uint8List.fromList(latin1.encode(out.toString()));
}
