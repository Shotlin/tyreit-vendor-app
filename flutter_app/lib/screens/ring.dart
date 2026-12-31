import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/phone.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';

Future<void> ringPage(BuildContext context) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const RingPage()));

/// On Today, only when something on this phone would keep an order quiet.
class RingWarning extends StatelessWidget {
  const RingWarning({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: phone.status,
      builder: (context, s, _) => s == null || s.ready
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Box(
                  color: C.blush,
                  edge: C.redDeep,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      const Icon(Icons.notifications_off, color: C.redDeep, size: 30),
                      const SizedBox(width: 10),
                      Expanded(child: Text(t('Orders may not ring on this phone'), style: ts(19, w: 800, c: C.redDeep))),
                    ]),
                    const SizedBox(height: 8),
                    Btn(t('Fix it now'), small: true, onTap: () => ringPage(context)),
                  ]))));
}

/// The switches that decide whether an order rings on a locked phone.
class RingPage extends StatefulWidget {
  const RingPage({super.key});
  @override
  State<RingPage> createState() => _RingPageState();
}

class _RingPageState extends State<RingPage> {
  late final AppLifecycleListener back = AppLifecycleListener(onResume: phone.check);

  @override
  void initState() {
    super.initState();
    back;
    phone.check();
  }

  @override
  void dispose() {
    back.dispose();
    super.dispose();
  }

  /// What the maker of this phone also needs switched on.
  static String? _maker(String brand) => switch (brand.toLowerCase()) {
        'xiaomi' || 'redmi' || 'poco' => t('Turn on Autostart for Tyre It Partner. In Battery saver choose No restrictions.'),
        'oppo' || 'realme' => t('Allow Auto launch and background activity for Tyre It Partner.'),
        'vivo' || 'iqoo' => t('Turn on Auto-start and allow high background power use.'),
        'oneplus' => t('Allow Auto launch and set Battery use to Unrestricted.'),
        'samsung' => t('In Battery, add Tyre It Partner to Never sleeping apps.'),
        'huawei' || 'honor' => t('In App launch, manage Tyre It Partner by hand and turn all switches on.'),
        _ => null,
      };

  Widget _step(String title, String why, {bool? done, String? button, VoidCallback? onTap}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Box(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(done == null ? Icons.info : done ? Icons.check_circle : Icons.cancel, size: 30, color: done == null ? C.mute : done ? C.leaf : C.redDeep),
          const SizedBox(width: 10),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: ts(19, w: 750, c: C.maroon)),
            if (done != true) Text(why, style: ts(16, c: C.mute)),
          ])),
        ]),
        if (done != true && button != null) ...[const SizedBox(height: 10), Btn(button, small: true, kind: Kind.dark, onTap: onTap)],
      ])));

  Future<void> _serverTest() async {
    try {
      final sent = await store.api.testPush();
      toast(null, sent ? t('Sent. It should ring in a few seconds.') : t('Tyre It could not send it.'), bad: !sent);
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: C.butter,
      appBar: AppBar(backgroundColor: C.butter, surfaceTintColor: Colors.transparent, foregroundColor: C.maroon, title: Text(t('Make orders ring'), style: ts(22, w: 800, c: C.maroon))),
      body: ListenableBuilder(
          listenable: Listenable.merge([store, phone.status, phone.delivery]),
          builder: (context, _) {
            final s = phone.status.value;
            final live = phone.delivery.value == 'live';
            final maker = _maker(s?.brand ?? '');
            return Screen(children: [
              if (!live) ...[
                Box(color: C.blush, child: Text(t('Ringing a closed app is not switched on yet. Keep this app open to hear new orders.'), style: ts(17, w: 700, c: C.maroon))),
                gap,
              ],
              _step(t('Allow notifications'), t('Without this the phone stays silent.'), done: s?.notifications, button: t('Allow'), onTap: () => phone.call('ask')),
              _step(t('Show over the locked screen'), t('So the order fills the screen like a call.'), done: s?.fullScreen, button: t('Allow'), onTap: () => phone.call('open', 'fullScreen')),
              _step(t('Do not let battery saving stop it'), t("Find Tyre It Partner and choose Don't optimise."), done: s?.battery, button: t('Open phone settings'), onTap: () => phone.call('open', 'battery')),
              _step(t('Alarm volume is up'), t('The ring uses the alarm volume.'), done: s?.volume, button: t('Open phone settings'), onTap: () => phone.call('open', 'sound')),
              if (maker != null) _step(t('One more step on this phone'), maker, button: t('Open phone settings'), onTap: () => phone.call('open', 'brand')),
              Btn(t('Try it: ring in 8 seconds'), kind: Kind.green, icon: Icons.ring_volume, onTap: () {
                phone.call('soon');
                toast(context, t('Now lock your phone and wait.'));
              }),
              if (live) ...[gap, Btn(t('Test from Tyre It'), kind: Kind.white, onTap: _serverTest)],
              gap,
              Box(
                  child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: C.leaf,
                      value: store.awake,
                      title: Text(t('Keep the screen on'), style: ts(19, w: 750, c: C.maroon)),
                      subtitle: Text(t('While this app is open. Good for a phone on charge at the counter.'), style: ts(15, c: C.mute)),
                      onChanged: store.keepAwake)),
            ]);
          }));
}
