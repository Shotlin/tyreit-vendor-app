import 'package:flutter_test/flutter_test.dart';
import 'package:partner/core/store.dart';
import 'package:partner/data/api.dart';
import 'package:partner/data/mock_api.dart';
import 'package:partner/data/models.dart';
import 'package:partner/data/sample.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// No stock change is ever lost without the vendor knowing.
class Flaky extends MockApi {
  Flaky() : super(delay: Duration.zero, persist: false);

  /// What a stock write answers with, while set.
  ApiCode? stockError;

  /// The server has ended the session.
  bool expired = false;

  /// Signs in a different shop.
  String? otherShop;
  final keys = <String>[];
  ApiCode? actionError;

  void _fail() {
    if (expired) throw const ApiException(ApiCode.unauthenticated);
    if (stockError != null) throw ApiException(stockError!);
  }

  /// The next change is applied but its answer never arrives.
  bool loseReply = false;

  @override
  Future<int?> adjustStock(String key, String offerId, {required int delta, int damagedDelta = 0, required String reason}) async {
    _fail();
    final version = await super.adjustStock(key, offerId, delta: delta, damagedDelta: damagedDelta, reason: reason);
    if (loseReply) {
      loseReply = false;
      throw const ApiException(ApiCode.offline);
    }
    return version;
  }

  @override
  Future<int?> updateStock(String offerId, {int? onHand, int? damaged, bool? sellAtMrp, int? proposedNetPricePaise, int? version}) async {
    _fail();
    return super.updateStock(offerId, onHand: onHand, damaged: damaged, sellAtMrp: sellAtMrp, proposedNetPricePaise: proposedNetPricePaise, version: version);
  }

  @override
  Future<BulkResult> bulkStock(Map<String, int> onHandBySku, {Map<String, int> versions = const {}}) async {
    _fail();
    return super.bulkStock(onHandBySku, versions: versions);
  }

  @override
  Future<void> accept(String key, String partId) async {
    keys.add(key);
    if (actionError != null) throw ApiException(actionError!);
    await super.accept(key, partId);
  }

  @override
  Future<Snapshot> fetch() async {
    if (expired) throw const ApiException(ApiCode.unauthenticated);
    final s = await super.fetch();
    if (otherShop == null) return s;
    return Snapshot.fromJson(s.toJson()..['partner'] = (s.partner.toJson()..['id'] = otherShop));
  }
}

void main() {
  late Flaky api;
  const car = 'offer-CEAT-18565R15';

  Future<void> settle() async {
    await Future<void>.delayed(Duration.zero);
    await store.refresh();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    api = Flaky();
    store = Store(api);
    await store.signIn(demoPhone, demoCode);
  });

  int free() => store.item(car).free;

  for (final code in [ApiCode.unavailable, ApiCode.internal, ApiCode.rateLimited, ApiCode.offline]) {
    test('a change is kept through ${code.name} and sent later', () async {
      final before = free();
      api.stockError = code;
      store.setFree(car, before + 5);
      await settle();
      expect(store.queue, hasLength(1));
      expect(free(), before + 5);
      expect(store.refused, isEmpty);
      api.stockError = null;
      await settle();
      expect(store.queue, isEmpty);
      expect(store.stuck, isFalse);
      expect((await api.fetch()).stock.firstWhere((s) => s.offerId == car).free, before + 5);
    });
  }

  test('new orders still arrive while a change cannot be sent', () async {
    api.stockError = ApiCode.internal;
    store.setFree(car, 3);
    await settle();
    final orders = store.orders.length;
    await api.demoNewOrder();
    await settle();
    expect(store.orders.length, orders + 1);
    expect(store.stuck, isTrue);
  });

  test('a refused change is told to the vendor, and stays told after a restart', () async {
    final before = free();
    api.stockError = ApiCode.validation;
    store.setFree(car, before + 5);
    await settle();
    expect(store.queue, isEmpty);
    expect(free(), before);
    expect(store.refused.single['tyre'], contains('185/65 R15'));
    await store.save();
    final reopened = Store(api);
    await reopened.load();
    expect(reopened.refused, store.refused);
  });

  test('rows of a stock sheet the server does not know are named', () async {
    store.setMany({'NOT-A-SKU': 4});
    await settle();
    expect(store.refused.single['tyre'], 'NOT-A-SKU');
  });

  test('an ended session keeps changes for the same shop', () async {
    final before = free();
    api.stockError = ApiCode.offline;
    store.setFree(car, before + 2);
    await settle();
    api.expired = true;
    await settle();
    expect(store.signedIn, isFalse);
    expect(store.queue, hasLength(1));
    api
      ..expired = false
      ..stockError = null;
    await store.signIn(demoPhone, demoCode);
    await settle();
    expect(store.queue, isEmpty);
    expect(free(), before + 2);
  });

  test('another shop signing in does not receive them, and is told', () async {
    final before = free();
    api.stockError = ApiCode.offline;
    store.setFree(car, before + 2);
    await settle();
    api.expired = true;
    await settle();
    api
      ..expired = false
      ..stockError = null
      ..otherShop = 'another';
    await store.signIn(demoPhone, demoCode);
    expect(store.queue, isEmpty);
    expect(store.refused.single['lost'], 1);
    expect(free(), before);
  });

  Future<StockItem> onServer() async => (await api.fetch()).stock.firstWhere((s) => s.offerId == car);

  test('a change whose answer was lost is applied once', () async {
    final before = free();
    api.loseReply = true;
    store.setFree(car, before - 2);
    await settle();
    await settle();
    expect(store.queue, isEmpty);
    expect((await onServer()).free, before - 2);
  });

  test('a tap is added to what the shop sold elsewhere meanwhile, not over it', () async {
    final before = free();
    api.offline = true;
    store.setFree(car, before - 1);
    await settle();
    api.offline = false;
    await api.adjustStock('other-phone', car, delta: -3, reason: 'counter_sale');
    await settle();
    expect((await onServer()).free, before - 4);
  });

  test('a full count made before another phone changed the stock is not written over it', () async {
    final before = free();
    api.stockError = ApiCode.offline;
    store.countFree(car, before + 10);
    await settle();
    api.stockError = null;
    await api.adjustStock('other-phone', car, delta: -3, reason: 'counter_sale');
    await settle();
    expect((await onServer()).free, before - 3);
    expect(store.refused.single['tyre'], contains('185/65 R15'));
  });

  test('a count made after our own tap is still accepted', () async {
    final before = free();
    api.stockError = ApiCode.offline;
    store.setFree(car, before - 1);
    store.countFree(car, before + 4);
    await settle();
    api.stockError = null;
    await settle();
    expect(store.refused, isEmpty);
    expect((await onServer()).free, before + 4);
  });

  test('an order action tried again after a server fault is the same request', () async {
    final id = store.orders.firstWhere((o) => o.status == PartStatus.placed).id;
    api.actionError = ApiCode.unavailable;
    expect(await store.send('accept:$id', (k) => api.accept(k, id)), ApiCode.unavailable);
    api.actionError = null;
    expect(await store.send('accept:$id', (k) => api.accept(k, id)), isNull);
    expect(api.keys.toSet(), hasLength(1));
  });
}
