import 'package:image_picker/image_picker.dart';
import 'phone.dart';

/// What the camera could make out on a tyre's side wall.
typedef TyreMarks = ({String? size, String? week});

/// Picks a size (185/65 R15, 100/90-17, 2.75-18, 145 R12) and the DOT week
/// (3225: week 32 of 2025) out of whatever text was read.
TyreMarks parseTyre(String text) {
  final flat = text.toUpperCase().replaceAll(',', '.').replaceAll('\n', ' ');
  String? size;
  final patterns = <(RegExp, String Function(Match))>[
    (RegExp(r'(?<!\d)(\d{2,3}) ?/ ?(\d{2,3}) ?Z?R ?(\d{2}(?:\.5)?)(?!\d)'), (m) => '${m[1]}/${m[2]} R${m[3]}'),
    (RegExp(r'(?<!\d)(\d{2,3}) ?/ ?(\d{2,3}) ?- ?(\d{2})(?!\d)'), (m) => '${m[1]}/${m[2]}-${m[3]}'),
    (RegExp(r'(?<!\d)(\d{1,2}\.\d{2}) ?- ?(\d{1,2})(?!\d)'), (m) => '${m[1]}-${m[2]}'),
    (RegExp(r'(?<!\d)(\d{3}) ?R ?(\d{2})(?!\d)'), (m) => '${m[1]} R${m[2]}'),
  ];
  for (final (pattern, shape) in patterns) {
    final m = pattern.firstMatch(flat);
    if (m != null) {
      size = shape(m);
      break;
    }
  }
  // The week ends the DOT code. Without the letters DOT, a number is only guessed at.
  String? week;
  final dot = flat.indexOf('DOT');
  if (dot >= 0) {
    for (final m in RegExp(r'(?<![0-9A-Z])(\d{4})(?![0-9A-Z])').allMatches(flat.substring(dot))) {
      final w = int.parse(m[1]!.substring(0, 2)), y = int.parse(m[1]!.substring(2));
      if (w >= 1 && w <= 53 && y >= 10 && y <= 40) {
        week = m[1];
        break;
      }
    }
  }
  return (size: size, week: week);
}

/// Set by tests, which have no camera.
Future<TyreMarks?> Function()? fakeRead;

/// Takes a photo and reads it on the phone itself. Null when nothing was taken.
Future<TyreMarks?> readTyre() async {
  if (fakeRead != null) return fakeRead!();
  final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 90);
  if (x == null) return null;
  return parseTyre(await phone.call<String>('read', x.path) ?? '');
}

/// The number under a barcode, from Android's own scanner.
Future<String?> scanCode() => phone.call<String>('scan');
