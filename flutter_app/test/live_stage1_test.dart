import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/data/api.dart';
import 'package:partner/data/http_api.dart';
import 'package:partner/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stock changes, the changes feed, open and closed, bookings and this phone's
/// address, against a running development server. It changes the seeded test
/// shop and puts it back:
///   flutter test test/live_stage1_test.dart --dart-define=LIVE_STAGE1=http://localhost:4400
const url = String.fromEnvironment('LIVE_STAGE1');

void say(String line) => print(line); // ignore: avoid_print

void main() {
  test('stage 1 works on a running server', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = HttpApi(url);
    final asked = await api.requestCode(const String.fromEnvironment('LIVE_DEALER', defaultValue: '+919000000102'));
    await api.verifyCode(asked.requestId, asked.devCode!, lang: 'en');

    final first = await api.fetch();
    say('${first.partner.legalName}: ${first.stock.length} offers, ${first.jobs.length} bookings, open ${first.availability.openNow} (${first.availability.reason.name}), poll ${api.pollEvery.inSeconds}s');

    // Plus one and minus one; the same key again changes nothing.
    final offer = first.stock.first;
    Future<StockItem> now() async => (await api.fetch()).stock.firstWhere((s) => s.offerId == offer.offerId);
    final key = uuid();
    final added = await api.adjustStock(key, offer.offerId, delta: 1, reason: 'received');
    final again = await api.adjustStock(key, offer.offerId, delta: 1, reason: 'received');
    expect(again, added);
    expect((await now()).onHand, offer.onHand + 1);
    await api.adjustStock(uuid(), offer.offerId, delta: -1, reason: 'counter_sale');
    expect((await now()).onHand, offer.onHand);
    say('stock ${offer.sku}: +1, repeated, -1, back to ${offer.onHand}');

    // A full count made from an old reading is refused.
    await expectLater(api.updateStock(offer.offerId, onHand: offer.onHand + 5, version: added),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCode.stockChanged)));
    final counted = await api.updateStock(offer.offerId, onHand: offer.onHand, version: (await now()).version);
    say('old count refused, fresh count taken at version $counted');
    await expectLater(api.adjustStock(uuid(), offer.offerId, delta: -100000, reason: 'correction'), throwsA(isA<ApiException>()));

    // Nothing new: the very same data comes back.
    await api.fetch();
    final quiet = await api.fetch();
    expect(await api.fetch(), same(quiet));

    // Close for an hour, then open again.
    final until = DateTime.now().add(const Duration(hours: 1));
    await api.pause(until);
    var s = await api.fetch();
    expect(s.availability.openNow, isFalse);
    expect(s.availability.reason, ShopState.paused);
    await api.pause(null);
    s = await api.fetch();
    expect(s.availability.reason, isNot(ShopState.paused));
    say('closed for an hour and reopened; now ${s.availability.reason.name}');

    final week = s.availability.week, holidays = s.availability.holidays;
    await api.setWeek([for (final d in week) d.copy()]);
    await api.setHolidays([...holidays, const Holiday('2027-03-25', 'Holi')]);
    s = await api.fetch();
    expect(s.availability.holidays.map((h) => h.date), contains('2027-03-25'));
    await api.setHolidays(holidays);
    say('week of ${week.length} days saved; a holiday added and removed');

    for (final j in s.jobs) {
      say('booking ${j.date} ${j.slot} ${j.status.name} next ${j.next.name}, ${j.tyres.length} tyre lines, ${j.work.length} extra work');
    }

    final delivery = await api.registerDevice('test-token-from-the-live-check', model: 'test');
    final sent = await api.testPush();
    await api.removeDevice('test-token-from-the-live-check');
    say('phone registered (push $delivery, sent $sent) and removed');
    await api.logout();
  }, skip: url.isEmpty ? 'give --dart-define=LIVE_STAGE1=…' : false, timeout: const Timeout(Duration(minutes: 3)));
}
