import '../data/hi.dart';

/// Strings are written in English where they are used; `data/hi.dart` holds the
/// Hindi. A test fails if any string has no Hindi.
String lang = 'en';
bool get isHindi => lang == 'hi';

String t(String s, [Map<String, Object>? vars]) {
  var out = isHindi ? hi[s] ?? s : s;
  vars?.forEach((k, v) => out = out.replaceAll('{$k}', '$v'));
  return out;
}

/// ₹1,23,456 — whole rupees, Indian grouping.
String rupees(int paise) {
  final v = (paise.abs() / 100).round().toString();
  var head = v.length > 3 ? v.substring(0, v.length - 3) : '';
  final tail = v.length > 3 ? v.substring(v.length - 3) : v;
  final parts = <String>[];
  while (head.length > 2) {
    parts.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  if (head.isNotEmpty) parts.insert(0, head);
  return '${paise < 0 ? '−' : ''}₹${[...parts, tail].join(',')}';
}

const _mEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _mHi = ['जन', 'फ़र', 'मार्च', 'अप्रैल', 'मई', 'जून', 'जुल', 'अग', 'सित', 'अक्टू', 'नव', 'दिस'];

String clock(DateTime d) {
  final time = '${(d.hour + 11) % 12 + 1}:${d.minute.toString().padLeft(2, '0')}';
  if (!isHindi) return '$time ${d.hour < 12 ? 'AM' : 'PM'}';
  // Said before the time, and by the part of the day.
  final h = d.hour;
  return '${h < 4 || h >= 20 ? 'रात' : h < 12 ? 'सुबह' : h < 16 ? 'दोपहर' : 'शाम'} $time';
}
bool sameDate(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today", "Tomorrow", "Yesterday" or "3 Jan".
String day(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final diff = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  return switch (diff) { 0 => t('Today'), 1 => t('Tomorrow'), -1 => t('Yesterday'), _ => '${d.day} ${(isHindi ? _mHi : _mEn)[d.month - 1]}' };
}

/// Time left, as 12:05 or 1:02:00.
String countdown(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  String two(int v) => v.toString().padLeft(2, '0');
  return s >= 3600 ? '${s ~/ 3600}:${two(s % 3600 ~/ 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
}
