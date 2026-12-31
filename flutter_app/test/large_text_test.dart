import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:partner/app.dart';
import 'package:partner/core/alert.dart';
import 'package:partner/core/i18n.dart';
import 'package:partner/core/store.dart';
import 'package:partner/data/mock_api.dart';
import 'package:partner/data/sample.dart';
import 'package:partner/screens/helpers.dart';
import 'package:partner/screens/numbers.dart';
import 'package:partner/screens/warranty.dart';
import 'package:partner/screens/whatsapp.dart';
import 'package:partner/ui/kit.dart';
import 'package:partner/ui/logo.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every main screen on a small phone with the phone's text turned right up, in
/// the app's own fonts. The app follows it up to 130% (app.dart), so that is what
/// this checks: a row or button that no longer fits at that size fails here.
Future<void> fonts() async {
  for (final (family, file) in [('Roboto', 'AnekLatin'), ('Anek', 'AnekLatin'), ('AnekExt', 'AnekExt'), ('AnekDeva', 'AnekDeva')]) {
    final bytes = File('assets/fonts/$file.ttf').readAsBytesSync();
    await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

Future<void> settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  clearNotice();
  await tester.pumpAndSettle();
}

/// Scrolls to the end of the page, so that everything on it is laid out.
Future<void> readThrough(WidgetTester tester, String where) async {
  await settle(tester);
  expect(tester.takeException(), isNull, reason: where);
  for (var i = 0; i < 8; i++) {
    final lists = find.byType(ListView);
    if (lists.evaluate().isEmpty) break;
    await tester.drag(lists.last, const Offset(0, -450), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: where);
  }
}

void main() {
  setUpAll(fonts);

  for (final language in ['en', 'hi']) {
    testWidgets('everything fits with large text ($language)', (tester) async {
      final now = DateTime(2027, 1, 4, 11, 30);
      SharedPreferences.setMockInitialValues({});
      Logo.still = true;
      Every.still = true;
      Alarm.mute = true;
      clearNotice();
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      store = Store(MockApi(delay: Duration.zero, clock: () => now, persist: false), clock: () => now);
      lang = language;
      store.chosenLanguage = true;
      await store.signIn(demoPhone, demoCode);
      await tester.pumpWidget(const PartnerApp());
      // The new order fills the screen first.
      await readThrough(tester, 'new order');
      await tester.tap(find.text(t('Stop ringing, look later')));
      await tester.pumpAndSettle();

      GoRouter router() => GoRouter.of(tester.element(find.byType(Scaffold).first));
      final order = store.orders.first.id;
      for (final path in ['/', '/orders', '/order/$order', '/stock', '/sell', '/add', '/check', '/bulk', '/money', '/profile', '/hours']) {
        router().go(path);
        await readThrough(tester, path);
      }
      router().go('/');
      await tester.pumpAndSettle();
      for (final (name, open) in <(String, Future<void> Function(BuildContext))>[
        ('numbers', numbersPage),
        ('claims', claimsPage),
        ('whatsapp', whatsappPage),
        ('helpers', helpersPage),
        ('new claim', (c) => Navigator.of(c, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const NewClaim()))),
      ]) {
        final context = tester.element(find.byType(Scaffold).first);
        open(context);
        await readThrough(tester, name);
        Navigator.of(context, rootNavigator: true).pop();
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
}
