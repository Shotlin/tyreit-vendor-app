import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'core/alert.dart';
import 'core/i18n.dart';
import 'core/phone.dart';
import 'core/store.dart';
import 'core/version.dart';
import 'screens/sell.dart';
import 'screens/common.dart';
import 'screens/add.dart';
import 'screens/alert.dart';
import 'screens/money.dart';
import 'screens/orders.dart';
import 'screens/profile.dart';
import 'screens/start.dart';
import 'screens/stock.dart';
import 'screens/today.dart';
import 'ui/kit.dart';
import 'ui/logo.dart';
import 'ui/theme.dart';

GoRouter makeRouter() => GoRouter(
        refreshListenable: store,
        redirect: (context, state) {
          final at = state.matchedLocation;
          final start = !store.chosenLanguage ? '/language' : !store.signedIn ? '/login' : null;
          if (start != null) return at == start ? null : start;
          return at == '/language' || at == '/login' ? '/' : null;
        },
        routes: [
          GoRoute(path: '/language', builder: (_, _) => const Language()),
          GoRoute(path: '/login', builder: (_, _) => const Login()),
          ShellRoute(builder: (context, state, child) => Shell(at: state.uri.path, child: child), routes: [
            GoRoute(path: '/', pageBuilder: (_, _) => const NoTransitionPage(child: Today())),
            GoRoute(path: '/orders', pageBuilder: (_, _) => const NoTransitionPage(child: Orders())),
            GoRoute(path: '/stock', pageBuilder: (_, _) => const NoTransitionPage(child: StockPage())),
            GoRoute(path: '/money', redirect: (_, _) => store.helper ? '/' : null, pageBuilder: (_, _) => const NoTransitionPage(child: Money())),
            GoRoute(path: '/profile', builder: (_, _) => const Profile()),
            GoRoute(path: '/order/:id', builder: (_, s) => OrderPage(s.pathParameters['id']!)),
            GoRoute(path: '/check', builder: (_, _) => const CheckStock()),
            GoRoute(path: '/bulk', builder: (_, _) => const BulkStock()),
            GoRoute(path: '/add', redirect: (_, _) => store.helper ? '/stock' : null, builder: (_, _) => const AddTyre()),
            GoRoute(path: '/sell', builder: (_, _) => const SellPage()),
          ]),
        ]);

/// Top bar, the four tabs, and the no-internet notice.
class Shell extends StatelessWidget {
  final String at;
  final Widget child;
  const Shell({super.key, required this.at, required this.child});

  static const _tabs = ['/', '/orders', '/stock', '/money'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final tab = _tabs.indexOf(at);
        // Inner pages keep their own tab lit; Help belongs to none.
        final lit = tab >= 0 ? tab : at.startsWith('/order') ? 1 : at == '/check' || at == '/bulk' || at == '/add' || at == '/sell' ? 2 : -1;
        // A helper has no Money tab.
        final tabs = store.helper ? 3 : 4;
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final fresh = store.waiting.length + store.unseen.length;
        final names = [t('Today'), t('Orders'), t('Stock'), t('Money')];
        const icons = [Icons.home_outlined, Icons.assignment_outlined, Icons.inventory_2_outlined, Icons.account_balance_wallet_outlined];
        const on = [Icons.home, Icons.assignment, Icons.inventory_2, Icons.account_balance_wallet];
        Widget icon(int i, bool selected) {
          final w = AppIcon(selected ? on[i] : icons[i], size: 30, color: selected ? C.butter : C.maroon);
          return i == 1 && fresh > 0 ? Badge(label: Text('$fresh'), backgroundColor: C.red, child: w) : w;
        }

        final body = Column(children: [
          if (store.offline || store.trouble || store.stuck)
            Semantics(
                liveRegion: true,
                child: Material(
                    color: C.marigold,
                    child: InkWell(
                        onTap: store.refresh,
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Row(children: [
                              AppIcon(store.offline ? Icons.wifi_off : Icons.cloud_off, color: C.maroon),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text(
                                      store.offline
                                          ? (store.queue.isEmpty ? t('No internet. Showing saved information. Tap to try again.') : t('No internet. Stock changes are saved and will be sent. Tap to try again.'))
                                          : store.trouble
                                              ? t('Tyre It is not answering. Showing saved information. Tap to try again.')
                                              : t('Stock changes are saved but not sent yet. We keep trying.'),
                                      style: ts(16, w: 700, c: C.maroon))),
                            ]))))),
          Expanded(child: child),
        ]);
        return Scaffold(
            appBar: AppBar(
                backgroundColor: C.butter,
                surfaceTintColor: Colors.transparent,
                toolbarHeight: 64,
                automaticallyImplyLeading: false,
                leading: tab >= 0 ? null : IconButton(tooltip: t('Back'), iconSize: 30, color: C.maroon, icon: const AppIcon(Icons.arrow_back), onPressed: () => context.canPop() ? context.pop() : context.go('/')),
                titleSpacing: tab >= 0 ? 16 : 0,
                title: Row(children: [
                  const Logo(h: 30),
                  const SizedBox(width: 10),
                  Expanded(child: Text(store.data?.partner.legalName ?? '', overflow: TextOverflow.ellipsis, style: ts(16, w: 700, c: C.mute))),
                ]),
                actions: [
                  if (at != '/profile')
                    Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: TextButton.icon(onPressed: () => context.push('/profile'), style: TextButton.styleFrom(minimumSize: const Size(52, 52), backgroundColor: C.white, foregroundColor: C.maroon), icon: const AppIcon(Icons.help_outline, size: 24), label: Text(t('Help'), style: ts(16, w: 700, c: C.maroon)))),
                ]),
            body: wide
                ? Row(children: [
                    NavigationRail(
                        backgroundColor: C.white,
                        indicatorColor: C.maroon,
                        minWidth: 108,
                        labelType: NavigationRailLabelType.all,
                        selectedIndex: lit < 0 || lit >= tabs ? null : lit,
                        onDestinationSelected: (i) => context.go(_tabs[i]),
                        destinations: [for (var i = 0; i < tabs; i++) NavigationRailDestination(icon: icon(i, false), selectedIcon: icon(i, true), label: Text(names[i], style: ts(16, w: 700, c: C.maroon)))]),
                    Expanded(child: body),
                  ])
                : body,
            bottomNavigationBar: wide
                ? null
                : TooltipVisibility(visible: false, child: NavigationBarTheme(
                    data: NavigationBarThemeData(labelTextStyle: WidgetStatePropertyAll(ts(15, w: 700, c: C.maroon))),
                    child: NavigationBar(
                        height: 76,
                        backgroundColor: C.white,
                        indicatorColor: lit < 0 ? Colors.transparent : C.maroon,
                        selectedIndex: lit < 0 || lit >= tabs ? 0 : lit,
                        onDestinationSelected: (i) => context.go(_tabs[i]),
                        destinations: [for (var i = 0; i < tabs; i++) NavigationDestination(icon: icon(i, false), selectedIcon: icon(i, lit >= 0), label: names[i])]))));
      });
}

class PartnerApp extends StatefulWidget {
  const PartnerApp({super.key});
  @override
  State<PartnerApp> createState() => _PartnerAppState();
}

class _PartnerAppState extends State<PartnerApp> {
  final router = makeRouter();
  String? ringingFor;

  @override
  void initState() {
    super.initState();
    store.addListener(_ring);
    phone.listen(_news);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ring();
      _openTapped();
    });
  }

  @override
  void dispose() {
    store.removeListener(_ring);
    Alarm.stop();
    super.dispose();
  }

  /// A message arrived or an alert was tapped.
  Future<void> _news() async {
    await store.refresh();
    await _openTapped();
  }

  Future<void> _openTapped() async {
    final part = await phone.call<String>('opened');
    if (part == null || !store.signedIn) return;
    if (store.data == null) await store.refresh();
    if (store.order(part) != null) router.go('/order/$part');
  }

  /// Rings while an order waits for an answer.
  void _ring() {
    final key = store.signedIn && store.sound ? store.alerting?.key : null;
    if (key == ringingFor) return;
    ringingFor = key;
    key == null ? Alarm.stop() : Alarm.start();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
      title: 'Tyre It Partner',
      theme: theme(),
      supportedLocales: const [Locale('en'), Locale('hi')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      builder: (context, child) => ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final a = store.signedIn ? store.alerting : null;
            return Localizations.override(context: context, locale: Locale(lang), child: MediaQuery.withClampedTextScaling(
                // Just under 1: Flutter's date and time pickers cannot take a floor equal to their own ceiling.
                minScaleFactor: .99,
                maxScaleFactor: 1.3,
                // Pages rebuild when the language changes.
                child: Stack(children: [
                  KeyedSubtree(key: ValueKey(lang), child: ExcludeSemantics(excluding: a != null, child: ExcludeFocus(excluding: a != null, child: child!))),
                  if (a != null) Positioned.fill(child: Overlay.wrap(key: ValueKey(a.key), child: OrderAlert(a, open: (id) => router.go('/order/$id')))),
                  const Positioned.fill(child: Notice()),
                  // A website is always the newest; an installed app can fall behind.
                  if (phone.android && tooOld(appVersion, store.data?.config.minVersion ?? '')) const Positioned.fill(child: UpdateNeeded()),
                ])));
          }));
}

/// This version is too old for the server: the only thing left to do is update.
class UpdateNeeded extends StatelessWidget {
  const UpdateNeeded({super.key});
  @override
  Widget build(BuildContext context) {
    final config = store.data?.config;
    return Material(
        color: C.butter,
        child: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const AppIcon(Icons.system_update, size: 72, color: C.maroon),
                      gap,
                      Text(t('Please update the app'), textAlign: TextAlign.center, style: ts(26, w: 800, c: C.maroon)),
                      gap,
                      Text(t('This version is too old to take orders.'), textAlign: TextAlign.center, style: ts(18, c: C.mute)),
                      gap,
                      if (config?.updateUrl != null) Btn(t('Update now'), icon: Icons.download, onTap: () => openUrl(context, config!.updateUrl!)),
                      if (config != null && config.supportPhone.isNotEmpty) ...[
                        gap,
                        Btn(t('Call Tyre It'), kind: Kind.white, icon: Icons.call, onTap: () => openUrl(context, 'tel:${config.supportPhone}')),
                      ],
                    ])))));
  }
}
