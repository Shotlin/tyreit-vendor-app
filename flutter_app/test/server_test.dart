import 'package:flutter_test/flutter_test.dart';
import 'package:partner/main.dart';

void main() {
  test('a released app only accepts an encrypted server address', () {
    expect(safeServer('https://api.tyreit.example'), isTrue);
    expect(safeServer('http://localhost:4400'), isTrue);
    expect(safeServer('http://api.tyreit.example'), isFalse);
    expect(safeServer('api.tyreit.example'), isFalse);
  });
}
