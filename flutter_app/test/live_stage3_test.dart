import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/data/api.dart';
import 'package:partner/data/http_api.dart';
import 'package:partner/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Helpers, counter sales, barcodes and taking part of an order, against a
/// running development server. It changes that server's data and puts back what
/// it can. Make orders first, in the backend (`node scripts/demo-orders.ts`):
///   flutter test test/live_stage3_test.dart --dart-define=LIVE_STAGE3=http://localhost:4400
const url = String.fromEnvironment('LIVE_STAGE3');
const dealer = String.fromEnvironment('LIVE_DEALER', defaultValue: '+919000000102');
const helperPhone = String.fromEnvironment('LIVE_HELPER', defaultValue: '+919000000900');

void say(String line) => print(line); // ignore: avoid_print

Future<HttpApi> signIn(String phone) async {
  FlutterSecureStorage.setMockInitialValues({});
  final api = HttpApi(url);
  final asked = await api.requestCode(phone);
  await api.verifyCode(asked.requestId, asked.devCode!, lang: 'en');
  return api;
}

void main() {
  test('stage 3 works on a running server', () async {
    SharedPreferences.setMockInitialValues({});
    final owner = await signIn(dealer);
    expect(owner.helper, isFalse);
    var data = await owner.fetch();

    // A sale at the counter, sent twice, then taken back.
    final offer = data.stock.firstWhere((s) => s.free >= 2);
    Future<int> onHand() async => (await owner.fetch()).stock.firstWhere((s) => s.offerId == offer.offerId).onHand;
    final key = uuid();
    await owner.sell(key, {offer.offerId: 1});
    await owner.sell(key, {offer.offerId: 1});
    expect(await onHand(), offer.onHand - 1);
    final sale = (await owner.salesToday()).first;
    expect(sale.canUndo, isTrue);
    await owner.undoSale(uuid(), sale.id);
    expect(await onHand(), offer.onHand);
    await expectLater(owner.sell(uuid(), {offer.offerId: 100000}), throwsA(isA<ApiException>()));
    say('counter sale of ${offer.sku}: once, then undone');

    // A barcode nobody knows, then named.
    const code = '8901234567890';
    final before = await owner.barcode(code);
    await owner.linkBarcode(code, offer.offerId);
    expect(await owner.barcode(code), offer.offerId);
    say('barcode: was ${before == null ? 'new' : 'known'}, now this tyre');

    // A helper gets in, sees no money, and is put out again.
    for (final h in await owner.helpers()) {
      if (h.phone == helperPhone) await owner.removeHelper(h.id);
    }
    await owner.addHelper(uuid(), 'Live check', helperPhone);
    final helper = await signIn(helperPhone);
    expect(helper.helper, isTrue);
    final seen = await helper.fetch();
    expect(seen.settlements, isEmpty);
    expect(seen.orders.map((o) => o.netPayablePaise).toSet(), everyElement(0));
    expect(seen.stock.map((s) => s.netPricePaise).toSet(), {0});
    await helper.fetch(); // the changes feed, as a helper
    await helper.salesToday();
    await expectLater(helper.helpers(), throwsA(isA<ApiException>()));
    await expectLater(helper.billSetup(), throwsA(isA<ApiException>()));
    say('helper: ${seen.orders.length} orders and ${seen.stock.length} tyres, no amounts');
    FlutterSecureStorage.setMockInitialValues({});
    final added = (await owner.helpers()).firstWhere((h) => h.phone == helperPhone);
    await owner.removeHelper(added.id);
    await expectLater(helper.salesToday(), throwsA(isA<ApiException>()));
    say('helper removed and locked out');

    // Part of an order.
    data = await owner.fetch();
    final order = data.orders.where((o) => o.status == PartStatus.placed && o.paid && o.units > 1).firstOrNull;
    if (order == null) {
      say('no waiting order of more than one tyre: partial accept not tried');
    } else {
      final total = order.units;
      var drop = 1;
      final have = <String, int>{};
      for (final l in order.lines) {
        have[l.key] = l.qty - (drop > 0 ? 1 : 0);
        drop = 0;
      }
      await owner.acceptPartial(uuid(), order.id, have);
      data = await owner.fetch();
      final parts = data.orders.where((o) => o.orderNumber == order.orderNumber).toList();
      expect(parts.firstWhere((o) => o.id == order.id).units, total - 1);
      expect(parts.where((o) => o.status == PartStatus.rejected).single.units, 1);
      say('${order.orderNumber}: accepted ${total - 1} of $total, the rest went back');
    }
    await owner.logout();
  }, skip: url.isEmpty ? 'give --dart-define=LIVE_STAGE3=…' : false, timeout: const Timeout(Duration(minutes: 3)));
}
