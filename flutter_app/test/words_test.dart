import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/core/i18n.dart';
import 'package:partner/core/version.dart';
import 'package:partner/data/hi.dart';

/// Every string the app shows has Hindi, with the same placeholders.
void main() {
  final shown = <String>{};
  final call = RegExp(r"\bt\(\s*'([^'\\]*(?:\\.[^'\\]*)*)'");
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
    for (final m in call.allMatches(f.readAsStringSync())) {
      shown.add(m[1]!.replaceAll(r"\'", "'"));
    }
  }

  test('no string is missing Hindi', () {
    expect(shown.where((s) => !hi.containsKey(s)).toList(), isEmpty);
  });

  test('placeholders match', () {
    final slot = RegExp(r'\{\w+\}');
    for (final e in hi.entries) {
      expect(slot.allMatches(e.value).map((m) => m[0]).toSet(), slot.allMatches(e.key).map((m) => m[0]).toSet(), reason: e.key);
    }
  });

  test('the app knows its own version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: $appVersion+'));
  });

  test('versions are compared number by number', () {
    expect(tooOld('2.0.0', '2.0.0'), isFalse);
    expect(tooOld('2.0.0', '2.0.1'), isTrue);
    expect(tooOld('2.9.0', '2.10.0'), isTrue);
    expect(tooOld('3.0.0', '2.10.0'), isFalse);
    expect(tooOld('2.0.0', ''), isFalse);
  });

  test('the time of day is said as people say it', () {
    final was = lang;
    addTearDown(() => lang = was);
    lang = 'en';
    expect(clock(DateTime(2027, 1, 4, 23, 59)), '11:59 PM');
    lang = 'hi';
    expect([for (final h in [2, 9, 13, 18, 23]) clock(DateTime(2027, 1, 4, h))], ['रात 2:00', 'सुबह 9:00', 'दोपहर 1:00', 'शाम 6:00', 'रात 11:00']);
  });
}

