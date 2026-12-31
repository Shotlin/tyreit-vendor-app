import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/data/models.dart';

/// Every list the backend sends a partner, shaped by its openapi.json
/// (test/fixtures/make.py), must be readable: with all fields, and with the
/// optional ones null.
void main() {
  final shapes = jsonDecode(File('test/fixtures/contract.json').readAsStringSync()) as Map<String, Object?>;
  final readers = <String, Object? Function(Map<String, Object?>)>{
    'me': PartnerProfile.fromJson,
    'stock': StockItem.fromJson,
    'orders': PartnerOrder.fromJson,
    'events': PartnerEvent.fromJson,
    'settlements': Settlement.fromJson,
    'tickets': Ticket.fromJson,
    'catalog': CatalogItem.fromJson,
    'changes': ChangeRequest.fromJson,
    'availability': Availability.fromJson,
    'jobs': Job.fromJson,
    'billsetup': BillSetup.fromJson,
    'config': AppConfig.fromJson,
  };

  for (final name in readers.keys) {
    test(name, () {
      for (final body in shapes[name] as List) {
        final map = body as Map<String, Object?>;
        for (final one in map['items'] is List ? map['items'] as List : [map]) {
          readers[name]!(one as Map<String, Object?>);
        }
      }
    });
  }
}
