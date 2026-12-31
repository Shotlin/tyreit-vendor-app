import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/app.dart';
import 'package:partner/core/alert.dart';
import 'package:partner/core/csv.dart';
import 'package:partner/core/i18n.dart';
import 'package:partner/core/phone.dart';
import 'package:partner/core/store.dart';
import 'package:partner/core/tyre_reader.dart';
import 'package:partner/data/api.dart';
import 'package:partner/data/mock_api.dart';
import 'package:partner/data/models.dart';
import 'package:partner/data/sample.dart';
import 'package:partner/screens/bill.dart';
import 'package:partner/screens/flows.dart';
import 'package:partner/screens/money.dart';
import 'package:partner/screens/hours.dart';
import 'package:partner/screens/stock.dart';
import 'package:partner/ui/kit.dart';
import 'package:partner/ui/logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The smallest phone we design for.
const small = Size(360, 640);
var now = DateTime(2027, 1, 4, 11, 30);
late MockApi api;

const car = 'offer-CEAT-18565R15';
StockItem stock(String sku) => store.bySku(sku)!;
PartnerOrder order(String number) => store.order('part-${number.toLowerCase()}')!;

Future<void> start(WidgetTester tester, {String language = 'en', bool signedIn = true, Size size = small}) async {
  now = DateTime(2027, 1, 4, 11, 30);
  SharedPreferences.setMockInitialValues({});
  Logo.still = true;
  Every.still = true;
  Alarm.mute = true;
  clearNotice();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  api = MockApi(delay: Duration.zero, clock: () => now, persist: false);
  store = Store(api, clock: () => now);
  lang = language;
  store.chosenLanguage = true;
  if (signedIn) await store.signIn(demoPhone, demoCode);
  await tester.pumpWidget(const PartnerApp());
  await tester.pumpAndSettle();
}

/// Lets the message banner's timer run out.
Future<void> finish(WidgetTester tester) async {
  clearNotice();
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder f) async {
  // Lists build their rows only when scrolled near.
  if (f.evaluate().isEmpty) await tester.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Finder button(String label) => find.widgetWithText(Btn, label);

Future<void> typeCode(WidgetTester tester, String code) async {
  for (final d in code.split('')) {
    await tap(tester, find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(InkWell, d)));
  }
}

/// Puts the ringing page aside, to work on the other screens.
Future<void> later(WidgetTester tester) => tap(tester, find.text(t('Stop ringing, look later')));

Future<void> go(WidgetTester tester, String path) async {
  (tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as dynamic).go(path);
  await tester.pumpAndSettle();
}

Future<void> addBill(WidgetTester tester) async {
  await tap(tester, button('Add your bill'));
  await tester.enterText(find.widgetWithText(TextField, 'Bill number'), 'B-104');
  await tester.pumpAndSettle();
  await tap(tester, button('Take a photo of the bill'));
  await tap(tester, button('Send this bill'));
}

Future<void> pack(WidgetTester tester) async {
  await tap(tester, button('Packed? Take a photo'));
  await tap(tester, button('Take photo'));
  await tap(tester, button('Tyres are ready'));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Real letter shapes, so overflow is judged as on a phone.
    for (final (family, file) in [('Anek', 'AnekLatin'), ('AnekExt', 'AnekExt'), ('AnekDeva', 'AnekDeva'), ('Roboto', 'AnekLatin')]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
    fakePick = (_) async => (name: 'photo.jpg', bytes: Uint8List.fromList(const [0]));
  });

  /// Answers as an Android phone that still blocks the ring.
  List<String> asPhone(WidgetTester tester, {bool allowed = false}) {
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(Phone.channel, (call) async {
      asked.add(call.method == 'open' ? 'open ${call.arguments}' : call.method);
      return call.method == 'status' ? {'brand': 'Xiaomi', 'model': 'Xiaomi 12', 'notifications': allowed, 'fullScreen': true, 'battery': allowed, 'volume': true, 'push': false} : null;
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(Phone.channel, null);
      phone.status.value = null;
    });
    return asked;
  }

  for (final language in ['en', 'hi']) {
    testWidgets('set up the bill once, then the app makes and shares it ($language)', (tester) async {
      final shared = <String>[];
      fakeShare = (name, bytes) async => shared.add('$name ${String.fromCharCodes(bytes.take(8))}');
      final usual = fakePick;
      fakePick = (_) async => (name: 'sign.jpg', bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2]));
      addTearDown(() {
        fakeShare = null;
        fakePick = usual;
      });
      await start(tester, language: language);
      await later(tester);
      await go(tester, '/profile');
      await tap(tester, button(t('Your GST bill')));
      await tester.enterText(find.widgetWithText(TextField, t('Letters for your bill numbers, like GT')), 'gt');
      await tap(tester, button(t('Take a photo')));
      await tap(tester, button(t('Save')));
      final saved = await store.api.billSetup();
      expect((saved.ready, saved.prefix), (true, 'GT'));

      // An accepted order: its bill is one tap, not a photo.
      final o = store.orders.firstWhere((o) => o.status == PartStatus.placed);
      await store.send('accept', (k) => store.api.accept(k, o.id));
      await go(tester, '/order/${o.id}');
      await tap(tester, button(t('Add your bill')));
      await tap(tester, button(t('See the PDF first')));
      await tap(tester, button(t('Make the bill')));
      expect(store.order(o.id)!.invoiceUploaded, isTrue);
      await tap(tester, find.descendant(of: find.byType(BottomSheet), matching: button(t('Share the bill'))));
      expect(shared, ['bill-draft.pdf %PDF-1.4', 'bill-GT-26-27-0001.pdf %PDF-1.4']);
      await finish(tester);
    });

    testWidgets('money shows when it is due and why it waits ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      await go(tester, '/money');
      final s = store.data!.settlements.firstWhere((s) => s.coming);
      expect(s.expectedOn != null || s.holdReason != null, isTrue);
      expect(find.textContaining(s.holdReason != null ? holdWords(s) : t('Expected {date}', {'date': ''}).trim()), findsWidgets);
      await finish(tester);
    });
  }

  for (final language in ['en', 'hi']) {
    testWidgets('a counter sale takes tyres off the shelf and can be undone ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      await tap(tester, button(t('Sold at the counter')));
      final before = stock('CEAT-18565R15').onHand;
      await tester.enterText(find.byType(TextField), '185/65');
      await tester.pumpAndSettle();
      await tap(tester, find.text('185/65 R15'));
      await tap(tester, button(t('Sold 1 tyre')));
      expect(stock('CEAT-18565R15').onHand, before - 1);
      expect(store.queue, isEmpty);
      await tap(tester, find.widgetWithText(TextButton, t('Undo')));
      expect(stock('CEAT-18565R15').onHand, before);
      await finish(tester);
    });

    testWidgets('part of an order can be accepted ($language)', (tester) async {
      await start(tester, language: language);
      await tap(tester, button(t('I cannot take this')));
      await tap(tester, button(t('I have only some')));
      await tap(tester, button(t('Accept {n} of {total}', {'n': 3, 'total': 4})));
      expect((order('TI-2041').status, order('TI-2041').units), (PartStatus.accepted, 3));
      final rest = store.order('part-ti-2041-rest')!;
      expect((rest.status, rest.units), (PartStatus.rejected, 1));
      expect(stock('CEAT-18565R15').free, 0);
      await finish(tester);
    });

    testWidgets('a helper works orders and stock and is never shown money ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      await go(tester, '/profile');
      await tap(tester, button(t('My helpers')));
      await tester.enterText(find.widgetWithText(TextField, t('Name')), 'Ramesh');
      await tester.enterText(find.widgetWithText(TextField, t('Mobile number')), '9123456780');
      await tap(tester, button(t('Add')));
      expect(find.text('+919123456780'), findsOneWidget);
      await tap(tester, find.byIcon(Icons.arrow_back));
      store.signOut();
      await store.signIn('+919123456780', demoCode);
      await tester.pumpAndSettle();
      expect(store.helper, isTrue);
      expect((store.data!.personName, store.data!.personPhone), ('Ramesh', '+919123456780'));
      void noMoney(String where) => expect(find.textContaining('₹'), findsNothing, reason: where);
      noMoney('ringing');
      await later(tester);
      for (final path in ['/', '/orders', '/stock', '/profile', '/order/part-ti-2041', '/order/part-ti-2035', '/order/part-ti-2030', '/sell', '/money', '/add']) {
        await go(tester, path);
        noMoney(path);
        final list = find.byType(ListView);
        for (var i = 0; i < 6 && list.evaluate().isNotEmpty; i++) {
          await tester.drag(list.first, const Offset(0, -500), warnIfMissed: false);
          await tester.pumpAndSettle();
          noMoney(path);
        }
      }
      // Back to the top of the list first.
      await go(tester, '/');
      await go(tester, '/stock');
      await tap(tester, find.textContaining('185/65 R15'));
      noMoney('stock item');
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await go(tester, '/order/part-ti-2038');
      await tap(tester, button(t('Add your bill')));
      expect(find.text(t('Ask the owner to add the bill for this order.')), findsOneWidget);
      noMoney('bill');
      await finish(tester);
    });
  }

  for (final language in ['en', 'hi']) {
    testWidgets('the shop’s numbers read as sentences ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      await tap(tester, button(t('My shop’s numbers')));
      expect(find.text(t('You usually answer an order in {n} minutes.', {'n': '4'})), findsOneWidget);
      expect(find.textContaining('₹'), findsNothing);
      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -500));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('WhatsApp alerts say they are in test mode ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      await go(tester, '/profile');
      await tap(tester, button(t('WhatsApp alerts')));
      expect(find.text(t('Test mode: no real WhatsApp message is sent yet.')), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, t('WhatsApp number')), '9812345678');
      await tap(tester, button(t('Send a test message')));
      final saved = await store.api.alertSettings();
      expect((saved.whatsapp, saved.number), (true, '+919812345678'));
      await finish(tester);
    });

    testWidgets('a warranty claim goes with photos and the damage ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      await tap(tester, button(t('Warranty claim')));
      await tap(tester, button(t('New claim')));
      await tap(tester, button(t('Send claim')));
      expect(await store.api.claims(), isEmpty);
      await tap(tester, button(t('Take a photo')));
      final field = find.widgetWithText(TextField, t('Which tyre (name and size)'));
      await tester.scrollUntilVisible(field, 200, scrollable: find.byType(Scrollable).last);
      await tester.enterText(field, 'CEAT Milaze X3 185/65 R15');
      await tester.scrollUntilVisible(find.text(t('Bulge')), 200, scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(find.text(t('Bulge')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('Bulge')));
      await tester.pumpAndSettle();
      await tap(tester, button(t('Send claim')));
      final claim = (await store.api.claims()).single;
      expect((claim.damage, claim.tyreName, claim.status), ('bulge', 'CEAT Milaze X3 185/65 R15', 'submitted'));
      expect(find.textContaining(claim.number), findsOneWidget);
      await finish(tester);
    });
  }

  test('a size and a week are read from the words on a tyre', () {
    expect(parseTyre('CEAT MILAZE X3\n185/65 R15 88T\nDOT 1CY7 ABCD 3225'), (size: '185/65 R15', week: '3225'));
    expect(parseTyre('100/90-17 55P').size, '100/90-17');
    expect(parseTyre('2.75-18 4PR').size, '2.75-18');
    expect(parseTyre('145 R12 LT').size, '145 R12');
    expect(parseTyre('MAX LOAD 1800 KG'), (size: null, week: null));
    expect(parseTyre('DOT ABCD 9999').week, isNull);
  });

  test('a sale made without internet is sent later, once', () async {
    SharedPreferences.setMockInitialValues({});
    final a = MockApi(delay: Duration.zero, persist: false);
    final s = Store(a);
    await s.signIn(demoPhone, demoCode);
    final before = s.item(car).onHand;
    a.offline = true;
    s.sell({car: 2});
    await s.refresh();
    expect((s.item(car).onHand, s.queue.length), (before - 2, 1));
    a.offline = false;
    await s.refresh();
    expect(s.queue, isEmpty);
    expect((await a.fetch()).stock.firstWhere((i) => i.offerId == car).onHand, before - 2);
    expect((await a.salesToday()).single.items.single.qty, 2);
  });

  test('a GSTIN is checked by its check digit', () {
    expect(validGstin(sampleGstin), isTrue);
    expect(validGstin('${sampleGstin.substring(0, 14)}${sampleGstin.endsWith('A') ? 'B' : 'A'}'), isFalse);
    expect(validGstin('09ABCDE1234F1'), isFalse);
  });

  testWidgets('an app older than the server allows asks for an update and nothing else', (tester) async {
    await start(tester);
    await later(tester);
    store.data = Snapshot.fromJson(store.data!.toJson()..['config'] = {'vendorApp': {'minVersion': '9.0.0', 'updateUrl': 'https://example.com/app.apk'}});
    store.setLanguage('en');
    await tester.pumpAndSettle();
    expect(find.text('Please update the app'), findsOneWidget);
    expect(button('Update now'), findsOneWidget);
    await finish(tester);
  });

  for (final language in ['en', 'hi']) {
    testWidgets('a phone that would stay quiet says so and leads to the fix ($language)', (tester) async {
      final asked = asPhone(tester);
      await start(tester, language: language);
      await store.linkPhone();
      await later(tester);
      expect(asked, containsAll(['words', 'status', 'token']));
      await tap(tester, button(t('Fix it now')));
      await tap(tester, button(t('Allow')));
      // This maker's extra switch is named further down the page.
      await tester.scrollUntilVisible(find.text(t('Turn on Autostart for Tyre It Partner. In Battery saver choose No restrictions.')), 200, scrollable: find.byType(Scrollable).first);
      await tap(tester, button(t('Try it: ring in 8 seconds')));
      expect(asked, containsAll(['ask', 'soon']));
      await finish(tester);
    });
  }

  testWidgets('a phone that is ready shows no warning', (tester) async {
    asPhone(tester, allowed: true);
    await start(tester);
    await store.linkPhone();
    await later(tester);
    expect(find.text('Orders may not ring on this phone'), findsNothing);
    await finish(tester);
  });

  testWidgets('a shop with 2000 tyres opens its stock and counts one', (tester) async {
    await start(tester);
    await later(tester);
    final one = store.stock.first;
    store.data = store.data!.copy(stock: [
      one,
      for (var i = 0; i < 2000; i++) StockItem.fromJson(one.toJson()..['offerId'] = 'offer-$i'..['sku'] = 'SKU-$i'),
    ]);
    final watch = Stopwatch()..start();
    await go(tester, '/stock');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Only the rows near the screen are built.
    expect(find.byType(Stepper2).evaluate().length, lessThan(30));
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    await finish(tester);
  });

  for (final language in ['en', 'hi']) {
    testWidgets('a vehicle booked for fitting goes from arrived to done ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      // The sample booking is at 15:00 today.
      await tap(tester, button(t('Vehicle has arrived')));
      await tap(tester, button(t('Start work')));
      await tap(tester, button(t('Check the fit')));
      await tap(tester, button(t('All checked')));
      await tap(tester, button(t('Work done — enter code')));
      await tester.enterText(find.byType(TextField), '0000');
      await tester.pumpAndSettle();
      await tap(tester, button(t('Finish the job')));
      expect(find.text(t('Wrong code. Ask again.')), findsWidgets);
      await tester.enterText(find.byType(TextField), sampleJobCode);
      await tester.pumpAndSettle();
      await tap(tester, button(t('Finish the job')));
      expect(store.data!.jobs.single.status, JobStatus.completed);
      await finish(tester);
    });
  }

  testWidgets('closing for an hour and opening again', (tester) async {
    await start(tester);
    await later(tester);
    expect(find.text('Shop is open'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Close'));
    await tap(tester, button('For 1 hour'));
    expect(find.text('Shop is closed'), findsOneWidget);
    expect(find.textContaining('Opens again'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Open now'));
    expect(store.data!.availability.openNow, isTrue);
    await finish(tester);
  });

  for (final language in ['en', 'hi']) {
    testWidgets('the hours page saves a day off and a holiday, and fits ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      await go(tester, '/profile');
      await tap(tester, button(t('Shop hours and holidays')));
      await tap(tester, find.byType(SwitchListTile));
      await tap(tester, button(t('Save hours')));
      expect(store.data!.availability.week.firstWhere((d) => d.day == 1).open, isFalse);
      // "now" in these tests is a Monday, so the shop is closed at once.
      expect(store.data!.availability.reason, ShopState.closedDay);
      await tap(tester, button(t('Add a holiday')));
      await tap(tester, find.descendant(of: find.byType(DatePickerDialog), matching: find.byType(TextButton)).last);
      expect(store.data!.availability.holidays.single.date, '2027-01-04');
      await finish(tester);
    });
  }

  test('closed for today ends at midnight in India', () {
    expect(endOfToday(DateTime.utc(2027, 1, 4, 12)).toUtc(), DateTime.utc(2027, 1, 4, 18, 30));
    expect(endOfToday(DateTime.utc(2027, 1, 4, 19)).toUtc(), DateTime.utc(2027, 1, 5, 18, 30));
  });

  for (final language in ['en', 'hi']) {
    testWidgets('a change that was not saved is shown until read, and fits ($language)', (tester) async {
      await start(tester, language: language);
      await later(tester);
      store.refused = [{'tyre': 'CEAT Milaze X3 185/65 R15'}, {'lost': 2}];
      store.trouble = true;
      await go(tester, '/money');
      await go(tester, '/');
      expect(find.textContaining('185/65 R15'), findsWidgets);
      expect(find.text(t('Tyre It is not answering. Showing saved information. Tap to try again.')), findsOneWidget);
      await tap(tester, button(t('OK, I will check')));
      expect(store.refused, isEmpty);
      await finish(tester);
    });
  }

  testWidgets('a new order goes from ring to handover', (tester) async {
    await start(tester);
    expect(find.text('NEW ORDER'), findsOneWidget);
    final before = stock('CEAT-18565R15');
    // Stock is held from the moment the customer orders.
    expect((before.free, before.reserved), (8, 4));
    await tap(tester, button('Yes, I have all 4. Accept'));
    expect(find.text('NEW ORDER'), findsNothing);
    expect(order('TI-2041').status, PartStatus.accepted);

    await addBill(tester);
    expect(order('TI-2041').invoiceUploaded, isTrue);
    await pack(tester);
    expect(order('TI-2041').status, PartStatus.ready);

    await tap(tester, button('Give tyres — enter code'));
    await typeCode(tester, '1111');
    expect(find.text('Wrong code. Ask again.'), findsOneWidget);
    expect(order('TI-2041').status, PartStatus.ready);
    await typeCode(tester, '7314');
    expect(order('TI-2041').status, PartStatus.fulfilled);
    final after = stock('CEAT-18565R15');
    expect((after.onHand, after.reserved, after.free), (before.onHand - 4, 0, 8));
    expect(store.data!.settlements.first.partId, 'part-ti-2041');
    await finish(tester);
  });

  testWidgets('saying no to a stock question because stock is short corrects the stock', (tester) async {
    await start(tester);
    await later(tester);
    final id = await api.demoStockCheck();
    await tester.pumpAndSettle();
    await tap(tester, button('I cannot take this'));
    await tap(tester, button('I have only some'));
    await tap(tester, button('Send'));
    expect(store.order(id)!.status, PartStatus.rejected);
    expect(stock('CEAT-145R12').free, 1);
    await finish(tester);
  });

  testWidgets('a late order says so and can still be answered', (tester) async {
    await start(tester);
    now = now.add(const Duration(minutes: 16));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const PartnerApp());
    await tester.pumpAndSettle();
    expect(find.text('Time is over. Answer now.'), findsWidgets);
    await tap(tester, button('Yes, I have all 4. Accept'));
    expect(order('TI-2041').status, PartStatus.accepted);
    await finish(tester);
  });

  testWidgets('an order that changed meanwhile is not overwritten', (tester) async {
    await start(tester);
    // Tyre It moved it to another partner while the page was open.
    await api.reject('elsewhere', 'part-ti-2041', 'Moved by operations');
    await tap(tester, button('Yes, I have all 4. Accept'));
    expect(order('TI-2041').status, PartStatus.rejected);
    expect(find.textContaining('This order has changed'), findsOneWidget);
    expect(find.text('NEW ORDER'), findsNothing);
    await finish(tester);
  });

  testWidgets('without internet an order is not shown as accepted, but stock changes are kept', (tester) async {
    await start(tester);
    api.offline = true;
    await tap(tester, button('Yes, I have all 4. Accept'));
    expect(order('TI-2041').status, PartStatus.placed);
    expect(find.textContaining('Nothing was sent'), findsOneWidget);
    await later(tester);

    store.setFree(car, 7);
    store.setFree(car, 5);
    store.setFree(car, 6);
    await tester.pumpAndSettle();
    expect(stock('CEAT-18565R15').free, 6);
    // The first tap was already tried and keeps its key; the later ones are added together.
    expect(store.queue.length, 2);
    expect(find.textContaining('Stock changes are saved'), findsOneWidget);

    api.offline = false;
    await store.refresh();
    await tester.pumpAndSettle();
    expect(store.queue, isEmpty);
    final server = (await api.fetch()).stock.firstWhere((s) => s.offerId == car);
    expect((server.free, server.onHand), (6, 10));
    await finish(tester);
  });

  testWidgets('a cancelled order must be seen and gives the stock back', (tester) async {
    await start(tester);
    await later(tester);
    final held = stock('CEAT-10080-17').reserved;
    await api.demoCancel();
    await tester.pumpAndSettle();
    expect(find.text('ORDER CANCELLED'), findsOneWidget);
    expect(stock('CEAT-10080-17').reserved, held - 2);
    await tap(tester, button('OK, I will not send it'));
    expect(store.unseen, isEmpty);
    expect(find.text('ORDER CANCELLED'), findsNothing);
    await finish(tester);
  });

  testWidgets('a changed order asks for a new bill', (tester) async {
    await start(tester);
    await later(tester);
    await api.demoModify();
    await tester.pumpAndSettle();
    expect(find.text('ORDER CHANGED'), findsOneWidget);
    await tap(tester, button('OK, I have seen this'));
    final o = order('TI-2038');
    expect((o.units, o.status, o.invoiceUploaded), (1, PartStatus.accepted, false));
    expect(stock('CEAT-10080-17').reserved, 1);
    expect(button('Add your bill'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a stock question holds the tyres on yes', (tester) async {
    await start(tester);
    await later(tester);
    final id = await api.demoStockCheck();
    await tester.pumpAndSettle();
    expect(find.text('DO YOU HAVE THESE?'), findsOneWidget);
    final before = stock('CEAT-145R12');
    await tap(tester, button('Yes, I have all 4. Accept'));
    expect(store.order(id)!.status, PartStatus.reserved);
    expect(stock('CEAT-145R12').reserved, before.reserved + 4);
    expect(find.text('DO YOU HAVE THESE?'), findsNothing);
    expect(store.data!.events.single.ackedAt, isNotNull);
    await finish(tester);
  });

  testWidgets('a stock question answered no empties that stock', (tester) async {
    await start(tester);
    await later(tester);
    final id = await api.demoStockCheck();
    await tester.pumpAndSettle();
    await tap(tester, button('I cannot take this'));
    await tap(tester, button('I do not have this tyre'));
    expect(store.order(id)!.status, PartStatus.rejected);
    expect(stock('CEAT-145R12').free, 0);
    await finish(tester);
  });

  testWidgets('an approved replacement: the old tyre is taken back and graded', (tester) async {
    await start(tester);
    await later(tester);
    await api.demoReturn();
    await tester.pumpAndSettle();
    expect(find.text('RETURN OR CHANGE'), findsOneWidget);
    expect(find.textContaining('Take it back'), findsOneWidget);
    await tap(tester, button('OK, I have seen this'));
    expect(store.unseen, isEmpty);
    await go(tester, '/');
    await tap(tester, button('Take back the old tyre'));
    await tap(tester, button('Damaged'));
    await tap(tester, button('I have the old tyre'));
    expect(store.data!.changes.single.received, ReturnCondition.damaged);
    expect(button('Take back the old tyre'), findsNothing);
    await finish(tester);
  });

  testWidgets('tyres cannot leave before the bill, even when already packed', (tester) async {
    await start(tester);
    await later(tester);
    await api.accept('k', 'part-ti-2041');
    await api.ready('k2', 'part-ti-2041');
    await expectLater(api.handover('k3', 'part-ti-2041', '7314'), throwsA(isA<ApiException>()));
    await store.refresh();
    await go(tester, '/order/part-ti-2041');
    expect(button('Add your bill'), findsOneWidget);
    expect(button('Give tyres — enter code'), findsNothing);
    await finish(tester);
  });

  testWidgets('a runner gets the tyres against their code', (tester) async {
    await start(tester);
    await later(tester);
    await go(tester, '/order/part-ti-2035');
    await tap(tester, button('Give to runner — enter code'));
    await typeCode(tester, '4821');
    expect(order('TI-2035').status, PartStatus.inTransit);
    expect(find.textContaining('Nothing more to do'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a delivery is started and closed with the customer code', (tester) async {
    await start(tester);
    await later(tester);
    await go(tester, '/order/part-ti-2038');
    await addBill(tester);
    await pack(tester);
    await tap(tester, button('Start delivery'));
    expect(order('TI-2038').status, PartStatus.inTransit);
    await tap(tester, button('Give tyres — enter code'));
    await typeCode(tester, '5926');
    expect(order('TI-2038').status, PartStatus.fulfilled);
    await finish(tester);
  });

  testWidgets('sign in from the first screen', (tester) async {
    await start(tester, signedIn: false);
    await tester.enterText(find.byType(TextField), '9000000000');
    await tester.pumpAndSettle();
    await tap(tester, button('Send code'));
    await tester.enterText(find.byType(TextField), demoCode);
    await tester.pumpAndSettle();
    await tap(tester, button('Sign in'));
    expect(find.textContaining('not invited'), findsOneWidget);
    await tap(tester, find.text('Change number'));
    await tap(tester, button('Use the sample number'));
    await tap(tester, button('Send code'));
    await tap(tester, button('Use the sample number'));
    await tap(tester, button('Sign in'));
    expect(store.signedIn, isTrue);
    expect(find.text('NEW ORDER'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('checking stock one tyre at a time', (tester) async {
    await start(tester);
    await later(tester);
    final stale = store.stock.where((s) => s.stale).length;
    expect(stale, greaterThan(0));
    await tap(tester, button('Check stock now'));
    for (var i = 0; i < stale; i++) {
      await tap(tester, find.textContaining('Yes, I have'));
    }
    expect(find.text('Stock is up to date'), findsOneWidget);
    expect(store.stock.where((s) => s.stale), isEmpty);
    await finish(tester);
  });

  testWidgets('many counts from a file', (tester) async {
    await start(tester);
    await later(tester);
    BulkStock.fakeFile = () async => 'code,brand,name,size,count\n"CEAT-18565R15",CEAT,Milaze,185,20\nnonsense,1\n';
    await tap(tester, find.text('Stock'));
    await tap(tester, button('Update many'));
    await tap(tester, button('Choose the file'));
    expect(find.textContaining('Rows we could not read: 3'), findsOneWidget);
    await tap(tester, button('Yes, change them'));
    final s = stock('CEAT-18565R15');
    expect((s.free, s.onHand), (20, 24));
    await finish(tester);
  });

  testWidgets('a new tyre is offered and waits for approval', (tester) async {
    await start(tester);
    await later(tester);
    await go(tester, '/add');
    await tap(tester, find.text('205/55 R16'));
    await tester.enterText(find.widgetWithText(TextField, 'Your price for each (₹)'), '5800');
    await tester.pumpAndSettle();
    await tap(tester, button('Send to Tyre It'));
    final s = stock('CEAT-20555R16');
    expect((s.status, s.netPricePaise, s.onHand), (OfferStatus.pendingApproval, 580000, 1));
    await finish(tester);
  });

  test('the stock sheet reads back what it wrote', () {
    final list = sampleStock(now);
    expect(readStockCsv(stockCsv(list), list).changes, isEmpty);
    expect(readStockCsv(stockCsv(list), list).badRows, isEmpty);
  });

  test('a retried action happens once', () async {
    final a = MockApi(delay: Duration.zero, persist: false);
    await a.reject('same', 'part-ti-2041', 'Out of stock');
    await a.reject('same', 'part-ti-2041', 'Out of stock');
    expect((await a.fetch()).stock.firstWhere((s) => s.offerId == car).reserved, 0);
    expect(uuid(), matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(uuid(), isNot(uuid()));
  });

  test('money and saved data survive', () async {
    expect(rupees(1234567800), '₹1,23,45,678');
    expect(rupees(-205000), '−₹2,050');
    final s = await MockApi(delay: Duration.zero, persist: false).fetch();
    expect(Snapshot.fromJson(s.toJson()).toJson(), s.toJson());
  });

  for (final language in ['en', 'hi']) {
    for (final size in [small, const Size(412, 915), const Size(1280, 800)]) {
      testWidgets('every page fits: $language ${size.width.round()}', (tester) async {
        await start(tester, language: language, size: size);
        // The alert, the reasons, then each page.
        await tap(tester, button(t('I cannot take this')));
        await tap(tester, find.byIcon(Icons.arrow_back));
        await later(tester);
        for (final path in ['/', '/orders', '/stock', '/money', '/profile', '/order/part-ti-2041', '/order/part-ti-2038', '/order/part-ti-2035', '/order/part-ti-2030', '/check', '/bulk', '/add']) {
          await go(tester, path);
          final list = find.byType(ListView);
          if (list.evaluate().isNotEmpty) {
            for (var i = 0; i < 8; i++) {
              await tester.drag(list.first, const Offset(0, -500), warnIfMissed: false);
              await tester.pumpAndSettle();
            }
          }
          expect(tester.takeException(), isNull, reason: path);
        }
        // The task sheets.
        await go(tester, '/order/part-ti-2038');
        await tap(tester, button(t('Add your bill')));
        expect(tester.takeException(), isNull, reason: 'bill');
        Navigator.of(tester.element(find.byType(BottomSheet))).pop();
        await go(tester, '/order/part-ti-2035');
        await tap(tester, button(t('Give to runner — enter code')));
        expect(tester.takeException(), isNull, reason: 'code');
        Navigator.of(tester.element(find.byType(BottomSheet))).pop();
        await go(tester, '/stock');
        await tap(tester, find.textContaining('185/65 R15'));
        expect(tester.takeException(), isNull, reason: 'stock item');
        // The other kinds of ringing page.
        Navigator.of(tester.element(find.byType(BottomSheet))).pop();
        await tester.pumpAndSettle();
        for (final ring in [api.demoStockCheck, api.demoModify, api.demoCancel, api.demoReturn]) {
          await ring();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'alert');
          await later(tester);
        }
        await finish(tester);
      });
    }
  }
}
