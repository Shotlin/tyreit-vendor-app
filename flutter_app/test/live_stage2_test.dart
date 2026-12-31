import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/data/api.dart';
import 'package:partner/data/http_api.dart';
import 'package:partner/data/models.dart';
import 'package:partner/data/sample.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's own GST bill and the payment dates, against a running development
/// server. It CHANGES that server's data: a bill cannot be taken back. Make
/// orders first, in the backend (`node scripts/demo-orders.ts`), then:
///   flutter test test/live_stage2_test.dart --dart-define=LIVE_STAGE2=http://localhost:4400
const url = String.fromEnvironment('LIVE_STAGE2');

void say(String line) => print(line); // ignore: avoid_print

void main() {
  test('stage 2 works on a running server', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = HttpApi(url);
    final asked = await api.requestCode(const String.fromEnvironment('LIVE_DEALER', defaultValue: '+919000000102'));
    await api.verifyCode(asked.requestId, asked.devCode!, lang: 'en');
    var data = await api.fetch();

    var setup = await api.billSetup();
    say('${setup.legalName}: bill ready ${setup.ready}, GSTIN ${setup.gstin == null ? 'missing' : 'on record'}, next ${setup.nextNumber}');
    if (!setup.ready) {
      final file = await api.upload('invoice', 'signature.jpg', File('test/fixtures/signature.jpg').readAsBytesSync());
      setup = await api.saveBillSetup({'prefix': 'GT', 'gstin': setup.gstin ?? sampleGstin, 'address': setup.address, 'signatureFileId': file, 'eInvoiceApplies': false, 'compositionScheme': false});
      expect(setup.ready, isTrue);
      say('set up, next ${setup.nextNumber}');
    }

    final order = data.orders.where((o) => o.paid && !o.invoiceUploaded && (o.status == PartStatus.placed || o.status == PartStatus.accepted || o.status == PartStatus.ready)).firstOrNull;
    expect(order, isNotNull, reason: 'make orders first: node scripts/demo-orders.ts');
    if (order!.status == PartStatus.placed) await api.accept(uuid(), order.id);

    final preview = await api.orderBill(order.id);
    say('${order.orderNumber}: can make ${preview.canIssue}, blockers ${preview.blockers.keys.toList()}, total ${preview.totalPaise}, GST ${preview.gstPaise}');
    expect(preview.canIssue, isTrue);
    expect(preview.totalPaise, order.invoiceAmountPaise);
    final draft = await api.draftBill(order.id);
    expect(String.fromCharCodes(draft.take(5)), '%PDF-');

    final key = uuid();
    await api.issueBill(key, order.id);
    await api.issueBill(key, order.id);
    final made = await api.orderBill(order.id);
    expect(made.issued, isTrue);
    final pdf = await api.billPdf(made.url!);
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    File('build/live-bill.pdf').writeAsBytesSync(pdf);
    data = await api.fetch();
    expect(data.orders.firstWhere((o) => o.id == order.id).invoiceUploaded, isTrue);
    say('bill ${made.number} made once, ${pdf.length} bytes, on the order');

    for (final s in data.settlements.where((s) => s.coming)) {
      say('payment ${s.orderNumber} ${s.amountPaise}: expected ${s.expectedOn}, held ${s.holdReason}');
    }
    await api.logout();
  }, skip: url.isEmpty ? 'give --dart-define=LIVE_STAGE2=…' : false, timeout: const Timeout(Duration(minutes: 3)));
}
