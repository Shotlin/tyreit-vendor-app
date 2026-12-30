import '../data/models.dart';

/// The stock list as a sheet that opens in Excel. Only the first and last
/// columns are read back: the code and the count free to sell.
String stockCsv(List<StockItem> stock) => [
      'code,brand,name,size,count',
      for (final s in stock) [s.sku, s.brandName, s.name, s.size, s.free].map((v) => '"${_safe('$v').replaceAll('"', '""')}"').join(','),
    ].join('\r\n');

/// A name must never run as a spreadsheet formula.
String _safe(String v) => RegExp(r'^[=+\-@\t]').hasMatch(v) ? "'$v" : v;

List<String> _cells(String line) {
  final out = <String>[];
  final b = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (quoted) {
      if (c != '"') {
        b.write(c);
      } else if (i + 1 < line.length && line[i + 1] == '"') {
        b.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',' || c == ';' || c == '\t') {
      out.add(b.toString().trim());
      b.clear();
    } else {
      b.write(c);
    }
  }
  return out..add(b.toString().trim());
}

/// New free counts by SKU from a filled sheet, and the rows that could not be read.
({Map<String, int> changes, List<int> badRows}) readStockCsv(String text, List<StockItem> stock) {
  final bySku = {for (final s in stock) s.sku: s};
  final changes = <String, int>{};
  final bad = <int>[];
  final lines = text.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'));
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].trim().isEmpty) continue;
    final c = _cells(lines[i]);
    if (i == 0 && c.first.toLowerCase() == 'code') continue;
    final item = bySku[c.first], n = c.length < 2 ? null : int.tryParse(c.last);
    if (item == null || n == null || n < 0 || n > 9999) {
      bad.add(i + 1);
    } else if (n != item.free) {
      changes[c.first] = n;
    }
  }
  return (changes: changes, badRows: bad);
}
