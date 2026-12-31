import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/data/api.dart';
import 'package:partner/data/http_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The shop's numbers, WhatsApp alerts and a warranty claim, against a running
/// development server. It leaves one claim behind and turns alerts off again.
///   flutter test test/live_stage4_test.dart --dart-define=LIVE_STAGE4=http://localhost:4400
const url = String.fromEnvironment('LIVE_STAGE4');
const dealer = String.fromEnvironment('LIVE_DEALER', defaultValue: '+919000000102');

void say(String line) => print(line); // ignore: avoid_print

void main() {
  test('stage 4 works on a running server', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final api = HttpApi(url);
    final asked = await api.requestCode(dealer);
    await api.verifyCode(asked.requestId, asked.devCode!, lang: 'en');

    final numbers = await api.numbers();
    expect(numbers.sentences, isNotEmpty);
    say('numbers: ${numbers.sentences.map((s) => s.code).join(', ')}');

    final number = '+91${dealer.substring(3)}';
    final on = await api.saveAlerts(true, number);
    expect((on.whatsapp, on.number), (true, number));
    expect(await api.testAlert(), isTrue);
    final off = await api.saveAlerts(false, null);
    expect(off.whatsapp, isFalse);
    say('WhatsApp: ${on.delivery}, test sent, off again');

    final photo = await api.upload('claim', 'damage.jpg', File('test/fixtures/signature.jpg').readAsBytesSync());
    final key = uuid();
    final claim = {'tyreName': 'Live check tyre', 'damage': 'bulge', 'fileIds': [photo], 'weekCode': '3225', 'customerName': 'Live check'};
    final made = await api.addClaim(key, claim);
    expect(await api.addClaim(key, claim), made);
    final mine = (await api.claims()).where((c) => c.number == made).toList();
    expect((mine.length, mine.first.status, mine.first.damage, mine.first.weekCode), (1, 'submitted', 'bulge', '3225'));
    say('claim $made: sent once');
  }, skip: url.isEmpty ? 'set LIVE_STAGE4' : false, timeout: const Timeout(Duration(minutes: 2)));
}
