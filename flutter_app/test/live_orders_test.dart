import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:partner/data/api.dart';
import 'package:partner/data/http_api.dart';
import 'package:partner/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Works three paid orders on a running development server, the way a dealer
/// would. It CHANGES that server's data. Make orders first, in the backend:
///   node scripts/demo-orders.ts
/// then here:
///   flutter test test/live_orders_test.dart --dart-define=LIVE_ORDERS=http://localhost:4400
/// It reads the customer's handover codes by signing in as the demo customer.
const url = String.fromEnvironment('LIVE_ORDERS');

Future<Map<String, Object?>> call(String method, String path, {Object? body, String? token}) async {
  final request = http.Request(method, Uri.parse('$url$path'))..headers['idempotency-key'] = uuid();
  if (token != null) request.headers['authorization'] = 'Bearer $token';
  if (body != null) {
    request.headers['content-type'] = 'application/json';
    request.body = jsonEncode(body);
  }
  final response = await http.Response.fromStream(await request.send());
  expect(response.statusCode, lessThan(300), reason: '$method $path: ${response.body}');
  return (jsonDecode(utf8.decode(response.bodyBytes)) as Map).cast();
}

void say(String line) => print(line); // ignore: avoid_print

void main() {
  test('a dealer works real orders', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = HttpApi(url);
    final asked = await api.requestCode('+919000000102');
    await api.verifyCode(asked.requestId, asked.devCode!, lang: 'en');
    final otp = await call('POST', '/v1/auth/otp/request', body: {'phone': '+919876500002', 'audience': 'customer'});
    final customer = (await call('POST', '/v1/auth/otp/verify', body: {'requestId': otp['requestId'], 'code': otp['devCode'], 'name': 'Demo Customer', 'acceptPrivacy': true}))['accessToken'] as String;

    var s = await api.fetch();
    PartnerOrder now(String id) => s.orders.firstWhere((o) => o.id == id);
    final placed = s.orders.where((o) => o.status == PartStatus.placed).toList();
    say('waiting: ${placed.map((o) => '${o.orderNumber} ${o.way.name} ${o.units} tyres').join(', ')}');
    final counter = placed.firstWhere((o) => o.way == Way.customerCollects);
    final delivery = placed.firstWhere((o) => o.way == Way.youDeliver);
    final refused = placed.where((o) => o.id != counter.id && o.id != delivery.id).firstOrNull;
    final bill = File('assets/img/d-receipt.png').readAsBytesSync();

    Future<String> code(PartnerOrder o) async => (await call('GET', '/v1/orders/${o.orderId}', token: customer))['handoverOtp'] as String;
    Future<void> addBill(PartnerOrder o) async {
      final file = await api.upload('invoice', 'bill.png', bill);
      await api.invoice(uuid(), o.id, fileId: file, invoiceNumber: 'DEMO-${o.orderNumber}', amountPaise: o.invoiceAmountPaise);
    }

    // At the counter.
    await api.accept(uuid(), counter.id);
    await addBill(counter);
    await api.ready(uuid(), counter.id, fileIds: [await api.upload('proof', 'packed.png', bill)], dotCodes: ['3226']);
    await expectLater(api.handover(uuid(), counter.id, '0000'), throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCode.otpInvalid)));
    await api.handover(uuid(), counter.id, await code(counter));
    s = await api.fetch();
    expect(now(counter.id).delivered, isTrue);
    say('${counter.orderNumber}: handed over, now ${now(counter.id).status.name}; payments ${s.settlements.map((p) => '${p.orderNumber} ${p.amountPaise} ${p.status.name}').join(', ')}');

    // Delivered by the dealer, and refused without a bill.
    await api.accept(uuid(), delivery.id);
    await api.ready(uuid(), delivery.id);
    await expectLater(api.dispatch(uuid(), delivery.id), throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCode.invalidState)));
    await addBill(delivery);
    await api.dispatch(uuid(), delivery.id);
    await api.handover(uuid(), delivery.id, await code(delivery));
    s = await api.fetch();
    expect(now(delivery.id).delivered, isTrue);
    say('${delivery.orderNumber}: dispatch refused without bill, then delivered');

    if (refused != null) {
      await api.reject(uuid(), refused.id, 'I do not have this tyre');
      s = await api.fetch();
      // A refused order moves to another partner or back to Tyre It.
      final after = s.orders.where((o) => o.id == refused.id).firstOrNull;
      say('${refused.orderNumber}: refused, now ${after?.status.name ?? 'gone from the list'}');
    }

    // The customer asks for a replacement; the dealer sees it and cannot take the tyre before approval.
    final theirs = await call('GET', '/v1/orders/${counter.orderId}', token: customer);
    final part = (theirs['parts'] as List).firstWhere((p) => (p as Map)['id'] == counter.id) as Map;
    final lineId = ((part['lines'] as List).first as Map)['id'] as String;
    await call('POST', '/v1/orders/${counter.orderId}/change-requests', body: {'type': 'replacement', 'lineId': lineId, 'reason': 'Bulge on the side wall'}, token: customer);
    s = await api.fetch();
    final change = s.changes.firstWhere((c) => c.partId == counter.id);
    final ring = s.events.where((e) => e.unseen && e.partId == counter.id).toList();
    expect(change.status, ChangeStatus.requested);
    expect(ring, isNotEmpty);
    await expectLater(api.receiveReturn(uuid(), change.id, condition: ReturnCondition.damaged), throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCode.invalidState)));
    for (final e in ring) {
      await api.ackEvent(e.id);
    }
    s = await api.fetch();
    expect(s.events.where((e) => e.unseen && e.partId == counter.id), isEmpty);
    say('${change.orderNumber}: replacement ${change.status.name} seen and acknowledged');

    final offer = s.stock.first;
    await api.confirmStock(offer.offerId);
    await api.openTicket('order', 'Test message from the partner app.', orderId: counter.orderId);
    s = await api.fetch();
    say('stock confirmed; tickets ${s.tickets.length}; events ${s.events.map((e) => e.kind.name).toSet().join(', ')}');
    await api.logout();
  }, skip: url.isEmpty ? 'give --dart-define=LIVE_ORDERS=…' : false, timeout: const Timeout(Duration(minutes: 3)));
}
