import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'core/alert.dart';
import 'core/i18n.dart';
import 'core/store.dart';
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
            GoRoute(path: '/money', pageBuilder: (_, _) => const NoTransitionPage(child: Money())),
            GoRoute(path: '/profile', builder: (_, _) => const Profile()),
            GoRoute(path: '/order/:id', builder: (_, s) => OrderPage(s.pathParameters['id']!)),
            GoRoute(path: '/check', builder: (_, _) => const CheckStock()),
            GoRoute(path: '/bulk', builder: (_, _) => const BulkStock()),
            GoRoute(path: '/add', builder: (_, _) => const AddTyre()),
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
        final lit = tab >= 0 ? tab : at.startsWith('/order') ? 1 : at == '/check' || at == '/bulk' || at == '/add' ? 2 : -1;
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final fresh = store.waiting.length + store.unseen.length;
        final names = [t('Today'), t('Orders'), t('Stock'), t('Money')];
        const icons = [Icons.home_outlined, Icons.assignment_outlined, Icons.inventory_2_outlined, Icons.account_balance_wallet_outlined];
        const on = [Icons.home, Icons.assignment, Icons.inventory_2, Icons.account_balance_wallet];
        Widget icon(int i, bool selected) {
          final w = Icon(selected ? on[i] : icons[i], size: 30, color: selected ? C.butter : C.maroon);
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
                              Icon(store.offline ? Icons.wifi_off : Icons.cloud_off, color: C.maroon),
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
                leading: tab >= 0 ? null : IconButton(tooltip: t('Back'), iconSize: 30, color: C.maroon, icon: const Icon(Icons.arrow_back), onPressed: () => context.canPop() ? context.pop() : context.go('/')),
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
                        child: TextButton.icon(onPressed: () => context.push('/profile'), style: TextButton.styleFrom(minimumSize: const Size(52, 52), backgroundColor: C.white, foregroundColor: C.maroon), icon: const Icon(Icons.help_outline, size: 24), label: Text(t('Help'), style: ts(16, w: 700, c: C.maroon)))),
                ]),
            body: wide
                ? Row(children: [
                    NavigationRail(
                        backgroundColor: C.white,
                        indicatorColor: C.maroon,
                        minWidth: 108,
                        labelType: NavigationRailLabelType.all,
                        selectedIndex: lit < 0 ? null : lit,
                        onDestinationSelected: (i) => context.go(_tabs[i]),
                        destinations: [for (var i = 0; i < 4; i++) NavigationRailDestination(icon: icon(i, false), selectedIcon: icon(i, true), label: Text(names[i], style: ts(16, w: 700, c: C.maroon)))]),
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
                        selectedIndex: lit < 0 ? 0 : lit,
                        onDestinationSelected: (i) => context.go(_tabs[i]),
                        destinations: [for (var i = 0; i < 4; i++) NavigationDestination(icon: icon(i, false), selectedIcon: icon(i, lit >= 0), label: names[i])]))));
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _ring());
  }

  @override
  void dispose() {
    store.removeListener(_ring);
    Alarm.stop();
    super.dispose();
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
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      builder: (context, child) => ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final a = store.signedIn ? store.alerting : null;
            return MediaQuery.withClampedTextScaling(
                // Just under 1: Flutter's date and time pickers cannot take a floor equal to their own ceiling.
                minScaleFactor: .99,
                maxScaleFactor: 1.3,
                // Pages rebuild when the language changes.
                child: Stack(children: [
                  KeyedSubtree(key: ValueKey(lang), child: ExcludeSemantics(excluding: a != null, child: ExcludeFocus(excluding: a != null, child: child!))),
                  if (a != null) Positioned.fill(child: Overlay.wrap(key: ValueKey(a.key), child: OrderAlert(a, open: (id) => router.go('/order/$id')))),
                  const Positioned.fill(child: Notice()),
                ]));
          }));
}
