import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:partner/data/api.dart';
import 'package:partner/data/http_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The real client against answers shaped as the contract describes them.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  http.Response ok(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
  http.Response fail(int status, String code) => http.Response(jsonEncode({'error': {'code': code, 'message': 'x'}}), status);
  Map<String, Object?> tokens(String n, {String role = 'dealer'}) => {'accessToken': 'access-$n', 'refreshToken': 'refresh-$n', 'expiresInSec': 900, 'audience': 'partner', 'user': {'phone': '+919000000102', 'name': 'R', 'role': role}};

  Future<HttpApi> signedIn(Future<http.Response> Function(http.Request) handle) async {
    final api = HttpApi('http://server.test/', client: MockClient((r) async => r.url.path == '/v1/auth/otp/verify' ? ok(tokens('1')) : handle(r)));
    await api.verifyCode('id', '123456', lang: 'en');
    return api;
  }

  test('an order action sends the token and its idempotency key', () async {
    late http.Request seen;
    final api = await signedIn((r) async {
      seen = r;
      return ok({});
    });
    await api.reject('key-1', 'part-9', 'Out of stock');
    expect(seen.url.toString(), 'http://server.test/v1/partner/orders/part-9/reject');
    expect(seen.headers['idempotency-key'], 'key-1');
    expect(seen.headers['authorization'], 'Bearer access-1');
    expect(jsonDecode(seen.body), {'reason': 'Out of stock'});
  });

  test('an expired token is renewed once and the request repeated with the same key', () async {
    var renewals = 0;
    final keys = <String?>[];
    final api = await signedIn((r) async {
      if (r.url.path == '/v1/auth/refresh') {
        renewals++;
        return ok(tokens('2'));
      }
      keys.add(r.headers['idempotency-key']);
      return r.headers['authorization'] == 'Bearer access-1' ? fail(401, 'UNAUTHENTICATED') : ok({});
    });
    await Future.wait([api.accept('k', 'a'), api.accept('k', 'a')]);
    expect(renewals, 1);
    expect(keys, everyElement('k'));
    expect(api.signedIn, isTrue);
  });

  test('a refused renewal signs out', () async {
    final api = await signedIn((r) async => fail(401, 'UNAUTHENTICATED'));
    await expectLater(api.accept('k', 'a'), throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCode.unauthenticated)));
    expect(api.signedIn, isFalse);
  });

  test('contract error codes and a dead network are told apart', () async {
    var down = false;
    final api = await signedIn((r) async => down ? throw http.ClientException('no network') : fail(409, 'INVALID_STATE'));
    Matcher code(ApiCode c) => throwsA(isA<ApiException>().having((e) => e.code, 'code', c));
    await expectLater(api.accept('k', 'a'), code(ApiCode.invalidState));
    down = true;
    await expectLater(api.accept('k', 'a'), code(ApiCode.offline));
  });

  test('someone who is not a dealer is turned away', () async {
    final api = HttpApi('http://server.test', client: MockClient((r) async => ok(tokens('1', role: 'customer'))));
    await expectLater(api.verifyCode('id', '123456', lang: 'en'), throwsA(isA<ApiException>()));
    expect(api.signedIn, isFalse);
  });

  test('a server fault while renewing the sign-in does not sign the shop out', () async {
    final api = await signedIn((r) async => r.url.path == '/v1/auth/refresh' ? http.Response('<html>502 Bad Gateway</html>', 502) : fail(401, 'UNAUTHENTICATED'));
    await expectLater(api.accept('k', 'a'), throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCode.unavailable)));
    expect(api.signedIn, isTrue);
  });

  test('one failed request among those of a refresh is reported as itself', () async {
    final api = await signedIn((r) async => r.url.path == '/v1/partner/me'
        ? ok({'id': 'p', 'legalName': 'x', 'phone': '+91', 'address': 'a', 'locality': 'l', 'openHours': '9-6', 'status': 'active', 'brands': <String>[], 'slaMinutes': 15, 'payoutReady': true})
        : fail(503, 'UNAVAILABLE'));
    await expectLater(api.fetch(), throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCode.unavailable)));
  });

  test('the sign-in is kept encrypted, survives a restart, and goes on logout', () async {
    SharedPreferences.setMockInitialValues({'tyreit.partner.session.v1': '{"refresh":"old-plain"}'});
    final api = await signedIn((r) async => ok({}));
    final again = HttpApi('http://server.test', client: MockClient((r) async => ok({})));
    await again.load();
    expect(again.signedIn, isTrue);
    expect((await SharedPreferences.getInstance()).getString('tyreit.partner.session.v1'), isNull);
    await api.logout();
    final after = HttpApi('http://server.test', client: MockClient((r) async => ok({})));
    await after.load();
    expect(after.signedIn, isFalse);
  });
}
