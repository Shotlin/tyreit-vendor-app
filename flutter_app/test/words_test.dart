import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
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
}
