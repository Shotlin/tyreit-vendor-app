import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/alert.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/mock_api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'flows.dart';
import 'helpers.dart';
import 'whatsapp.dart';
import 'hours.dart';
import 'bill.dart';
import 'ring.dart';
import '../core/phone.dart';
import 'today.dart';

class Profile extends StatelessWidget {
  const Profile({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        final p = store.partner, api = store.api;
        final data = store.data!;
        final brands = {for (final s in data.stock) s.brandName}.join(', ');
        return Screen(children: [
          Head(p.legalName, sub: brands.isEmpty ? t('Service partner') : t('{brands} service partner', {'brands': brands})),
          Box(color: C.blush, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t('Need help?'), style: ts(21, w: 750, c: C.maroon)),
            const SizedBox(height: 8),
            Btn(t('Call Tyre It'), icon: Icons.call, small: true, onTap: () => callSupport(context)),
            // Tyre It takes written requests from the owner only.
            if (!store.helper) ...[
              const SizedBox(height: 8),
              Btn(t('Write to Tyre It'), icon: Icons.edit, kind: Kind.white, small: true, onTap: () => ticketSheet(context, t('General help'))),
            ],
            for (final k in data.tickets.take(3)) ...[
              Fact('${k.number} · ${k.status == 'resolved' || k.status == 'closed' ? t('Solved') : t('Open')}', k.messages.firstOrNull?.body ?? ''),
              if (k.messages.length > 1 && k.messages.last.from == 'support') Fact(t('Tyre It says'), k.messages.last.body, icon: Icons.support_agent),
            ],
          ])),
          gap,
          Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('Language'), style: ts(19, w: 750, c: C.maroon)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Btn('English', small: true, kind: lang == 'en' ? Kind.dark : Kind.white, onTap: () => store.setLanguage('en'))),
              const SizedBox(width: 8),
              Expanded(child: Btn('हिंदी', small: true, kind: lang == 'hi' ? Kind.dark : Kind.white, onTap: () => store.setLanguage('hi'))),
            ]),
            SwitchListTile(contentPadding: EdgeInsets.zero, activeThumbColor: C.red, value: store.sound, title: Text(t('Ring for new orders'), style: ts(19, w: 700, c: C.maroon)), onChanged: store.setSound),
            Btn(t('Hear the ring'), icon: Icons.volume_up, kind: Kind.quiet, small: true, onTap: Alarm.test),
          ])),
          gap,
          Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('My shop'), style: ts(21, w: 750, c: C.maroon)),
            if (store.helper) Text(t('You are signed in as a helper.'), style: ts(16, c: C.mute)),
            if (data.personName.isNotEmpty) Fact(t('Name'), data.personName, icon: Icons.person),
            Fact(t('Sign-in number'), data.personPhone, icon: Icons.phone_android),
            Fact(t('Number customers see'), p.phone, icon: Icons.call),
            Fact(t('Pickup address'), p.address, icon: Icons.place),
            Fact(t('Open hours'), p.openHours, icon: Icons.schedule),
            if (p.gstin != null) Fact(t('GSTIN'), p.gstin!, icon: Icons.badge),
            if (!store.helper) Fact(t('Money goes to'), p.payoutAccountMasked == null ? t('Not added yet') : t('Bank account {account}', {'account': p.payoutAccountMasked!}), icon: Icons.account_balance),
            Fact(t('Answer new orders within'), t('{n} minutes', {'n': p.slaMinutes}), icon: Icons.timer),
            Fact(
                t('Account'),
                switch (p.status) {
                  PartnerStatus.active => t('Approved and active'),
                  PartnerStatus.suspended => t('Stopped'),
                  _ => t('Waiting for approval'),
                },
                icon: Icons.verified),
            const SizedBox(height: 8),
            if (phone.android) ...[
              Btn(t('Make orders ring'), kind: Kind.white, small: true, icon: Icons.ring_volume, onTap: () => ringPage(context)),
              const SizedBox(height: 8),
            ],
            if (!store.helper) ...[
              Btn(t('WhatsApp alerts'), kind: Kind.white, small: true, icon: Icons.chat, onTap: () => whatsappPage(context)),
              const SizedBox(height: 8),
              Btn(t('My helpers'), kind: Kind.white, small: true, icon: Icons.group, onTap: () => helpersPage(context)),
              const SizedBox(height: 8),
              Btn(t('Your GST bill'), kind: Kind.white, small: true, icon: Icons.receipt_long, onTap: () => billSetupPage(context)),
            const SizedBox(height: 8),
            Btn(t('Shop hours and holidays'), kind: Kind.white, small: true, icon: Icons.schedule, onTap: () => hoursPage(context)),
              const SizedBox(height: 8),
              Btn(t('Ask to change these'), kind: Kind.quiet, small: true, onTap: () => ticketSheet(context, t('Change my shop details'), profile: true)),
            ],
          ])),
          if (api is MockApi) ...[gap, _Demo(api)],
          gap,
          Btn(t('Log out'), kind: Kind.white, small: true, icon: Icons.logout, onTap: () async {
            // Send what is waiting first, so nothing is thrown away by logging out.
            if (store.queue.isNotEmpty) await store.refresh();
            if (!context.mounted) return;
            final unsent = store.queue.length;
            final yes = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                        backgroundColor: C.butter,
                        title: Text(t('Log out?'), style: ts(22, w: 750, c: C.maroon)),
                        content: Text([if (unsent > 0) t('{n} stock changes are not sent yet and will be lost.', {'n': unsent}), t('New orders will not ring until you sign in again.')].join(' '), style: ts(17, c: C.maroon)),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('No'), style: ts(19, w: 700, c: C.maroon))),
                          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Yes, log out'), style: ts(19, w: 700, c: C.red))),
                        ]));
            if (yes == true) store.signOut();
          }),
        ]);
      });
}

/// Plays the part of customers and Tyre It until the backend is connected.
class _Demo extends StatelessWidget {
  final MockApi api;
  const _Demo(this.api);
  @override
  Widget build(BuildContext context) {
    Widget b(String text, Future<bool> Function() run) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Btn(text, small: true, kind: Kind.white, onTap: () async {
          final ok = await run();
          if (!context.mounted) return;
          ok ? context.go('/') : toast(context, t('There is no order for this yet.'), bad: true);
        }));
    return Box(color: const Color(0xFFEDE6DA), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t('Practice (sample mode)'), style: ts(19, w: 750, c: C.maroon)),
      Text(t('Try what happens. No real orders or money.'), style: ts(15, c: C.mute)),
      b(t('A new order comes'), () async {
        await api.demoNewOrder();
        return true;
      }),
      b(t('A customer changes an order'), api.demoModify),
      b(t('A customer cancels an order'), api.demoCancel),
      b(t('A customer asks if you have a tyre'), () async {
        await api.demoStockCheck();
        return true;
      }),
      b(t('A replacement is approved'), api.demoReturn),
      SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeThumbColor: C.red,
          value: api.offline,
          title: Text(t('Pretend there is no internet'), style: ts(17, w: 650, c: C.maroon)),
          onChanged: (v) {
            api.offline = v;
            store.refresh();
          }),
      Btn(t('Start the sample again'), small: true, kind: Kind.quiet, onTap: () {
        api.reset();
        store.queue.clear();
        store.refused.clear();
        store.silenced.clear();
        store.refresh();
        context.go('/');
      }),
    ]));
  }
}
