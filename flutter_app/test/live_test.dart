import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/data/http_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Signs in to a running development server as its seeded test dealer and reads
/// everything the app shows. Changes nothing. Skipped unless the address is given:
///   flutter test test/live_test.dart --dart-define=LIVE_API=http://localhost:4400
const url = String.fromEnvironment('LIVE_API');

void main() {
  test('the app reads a running server', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = HttpApi(url);
    final request = await api.requestCode('+919000000102');
    expect(request.devCode, isNotNull, reason: 'only a development server shows its code');
    await api.verifyCode(request.requestId, request.devCode!, lang: 'en');
    final s = await api.fetch();
    final catalog = await api.catalog('');
    final csv = await api.statement(DateTime.now().subtract(const Duration(days: 90)), DateTime.now());
    // ignore: avoid_print
    print('${s.partner.legalName}: ${s.stock.length} offers, ${s.orders.length} orders (${s.orders.map((o) => o.status.name).toSet().join(', ')}), '
        '${s.events.length} events, ${s.settlements.length} payments, ${s.tickets.length} tickets, ${catalog.length} catalogue items, '
        'statement ${csv.split('\n').length} lines, support ${s.config.supportPhone}');
    expect(s.partner.legalName, isNotEmpty);
    expect(s.stock, isNotEmpty);
    await api.logout();
    expect(api.signedIn, isFalse);
  }, skip: url.isEmpty ? 'give --dart-define=LIVE_API=…' : false);
}
