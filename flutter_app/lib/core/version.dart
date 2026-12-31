/// The same as pubspec.yaml; a test keeps them so.
const appVersion = '2.0.0';

/// Whether [current] is older than [minimum], number by number: 2.10.0 is newer than 2.9.0.
bool tooOld(String current, String minimum) {
  List<int> parts(String v) => [for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? 0];
  if (minimum.isEmpty) return false;
  final a = parts(current), b = parts(minimum);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}
