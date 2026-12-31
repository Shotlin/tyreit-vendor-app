import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'numbers.dart';
import 'warranty.dart';
import 'flows.dart';
import 'hours.dart';
import 'jobs.dart';
import 'ring.dart';

/// Today's jobs, the most urgent first. Each card has one button.
class Today extends StatelessWidget {
  const Today({super.key});

  static int _urgency(PartnerOrder o) => store.unseenFor(o.id) != null
      ? 0
      : store.returnFor(o.id) != null
          ? 5
          : switch (o.status) { PartStatus.awaitingConfirmation || PartStatus.placed => 1, PartStatus.accepted => 2, PartStatus.ready => 3, PartStatus.inTransit => 4, _ => 9 };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        final jobs = store.orders.where((o) => nextStep(o) != null).toList()..sort((a, b) => _urgency(a) != _urgency(b) ? _urgency(a) - _urgency(b) : a.due.compareTo(b.due));
        final fittings = jobsNow(), later = jobsLater();
        final count = jobs.length + fittings.length;
        final stale = store.stock.where((s) => s.stale).length;
        final coming = store.data!.settlements.where((s) => s.coming).fold(0, (a, s) => a + s.amountPaise);
        return Screen(children: [
          Head(count == 0 ? t('No work waiting') : count == 1 ? t('1 thing to do') : t('{n} things to do', {'n': count}), sub: count == 0 ? null : t('Start from the top.')),
          const ShopStatus(),
          gap,
          const RingWarning(),
          if (store.refused.isNotEmpty) ...[const RefusedNotice(), gap],
          if (!store.sawGuide && jobs.isEmpty) ...[const _Guide(), gap],
          if (count == 0)
            Box(child: Column(children: [
              ExcludeSemantics(child: Image.asset('assets/img/fitter-thumb.webp', height: 170, errorBuilder: (_, _, _) => const SizedBox(height: 40))),
              const SizedBox(height: 8),
              Text(t('All done. We will ring when an order comes.'), textAlign: TextAlign.center, style: ts(20, w: 650, c: C.maroon)),
              Text(t('Keep this app open and the volume up.'), textAlign: TextAlign.center, style: ts(16, c: C.mute)),
            ])),
          // The most urgent job stays on top; the how-to comes right after it.
          for (final (i, o) in jobs.indexed) ...[JobCard(o, first: i == 0), gap, if (i == 0 && !store.sawGuide) ...[const _Guide(), gap]],
          for (final j in fittings) ...[FittingCard(j), gap],
          if (later.isNotEmpty) ...[
            Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('Coming for fitting'), style: ts(19, w: 750, c: C.maroon)),
              for (final j in later.take(5)) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${slotText(j)} · ${j.vehicle ?? j.customerName ?? ''}', style: ts(17, c: C.maroon))),
            ])),
            gap,
          ],
          if (stale > 0) ...[
            Box(color: C.blush, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(stale == 1 ? t('Check 1 tyre in your stock') : t('Check {n} tyres in your stock', {'n': stale}), style: ts(20, w: 750, c: C.maroon)),
              Text(t('You have not confirmed them for some days. It takes a minute.'), style: ts(16, c: C.mute)),
              const SizedBox(height: 10),
              Btn(t('Check stock now'), icon: Icons.fact_check, kind: Kind.dark, small: true, onTap: () => context.push('/check')),
            ])),
            gap,
          ],
          Btn(t('Sold at the counter'), icon: Icons.point_of_sale, kind: Kind.white, small: true, onTap: () => context.push('/sell')),
          const SizedBox(height: 8),
          Btn(t('My shop’s numbers'), icon: Icons.insights, kind: Kind.white, small: true, onTap: () => numbersPage(context)),
          const SizedBox(height: 8),
          Btn(t('Warranty claim'), icon: Icons.verified_user, kind: Kind.white, small: true, onTap: () => claimsPage(context)),
          gap,
          if (!store.helper) Box(label: t('Money coming to you'), onTap: () => context.go('/money'), child: Row(children: [
            const Icon(Icons.account_balance_wallet, color: C.leaf, size: 34),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('Money coming to you'), style: ts(16, c: C.mute)), Text(rupees(coming), style: ts(28, w: 800, c: C.maroon, tab: true))])),
            const Icon(Icons.chevron_right, color: C.mute),
          ])),
        ]);
      });
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _wait());

  Widget _wait() => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (store.offline || store.trouble) ...[
              const Icon(Icons.wifi_off, size: 56, color: C.mute),
              Text(store.offline ? t('No internet') : t('Tyre It is not answering'), textAlign: TextAlign.center, style: ts(24, w: 750, c: C.maroon)),
              gap,
              Btn(t('Try again'), full: false, onTap: store.refresh),
            ] else
              const CircularProgressIndicator(color: C.red),
          ])));
}

class JobCard extends StatelessWidget {
  final PartnerOrder o;
  final bool first;
  const JobCard(this.o, {super.key, this.first = false});

  @override
  Widget build(BuildContext context) {
    final step = nextStep(o);
    final late = isLate(o, store.now());
    return Box(
        edge: first ? C.red : null,
        onTap: () => context.push('/order/${o.id}'),
        label: t('Order {id}', {'id': o.orderNumber}),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            stageTag(o),
            const SizedBox(width: 8),
            Expanded(child: Text(o.orderNumber, textAlign: TextAlign.end, style: ts(15, c: C.mute, tab: true))),
          ]),
          const SizedBox(height: 8),
          for (final l in o.lines) LineRow(l, pic: 56),
          const SizedBox(height: 6),
          if (o.status == PartStatus.placed && o.acceptBy != null)
            Every((_) {
              final left = o.acceptBy!.difference(store.now());
              return Text(left.isNegative ? t('Time is over. Answer now.') : t('Answer in {time}', {'time': countdown(left)}), style: ts(19, w: 750, c: C.redDeep, tab: true));
            })
          else if (o.open)
            Text('${readyByText(o, store.now())}${late ? ' · ${t('LATE')}' : ''}', style: ts(17, w: 650, c: late ? C.redDeep : C.maroon)),
          Row(children: [Icon(wayIcon(o), size: 18, color: C.mute), const SizedBox(width: 6), Expanded(child: Text(wayText(o), style: ts(16, c: C.mute)))]),
          if (step != null) ...[
            const SizedBox(height: 10),
            Btn(step.label, icon: step.icon, kind: step.kind, small: !first, onTap: answeredOnAlert(o) ? () => showAlert(o) : () => doNext(context, o)),
          ],
        ]));
  }
}

/// Brings the full-screen answer page back for something that was silenced.
void showAlert(PartnerOrder o) => store.unsilence(Alert(event: store.unseenFor(o.id), order: o).key);

/// Shown until the partner taps it away: the whole job in four pictures.
class _Guide extends StatelessWidget {
  const _Guide();
  @override
  Widget build(BuildContext context) {
    Widget step(int n, IconData i, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          CircleAvatar(radius: 17, backgroundColor: C.maroon, child: Text('$n', style: ts(18, w: 800, c: C.butter))),
          const SizedBox(width: 10),
          Icon(i, color: C.red),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: ts(18, w: 650, c: C.maroon))),
        ]));
    return Box(color: C.mint, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('Every order has 4 steps'), style: ts(20, w: 750, c: C.maroon)),
      const SizedBox(height: 6),
      step(1, Icons.notifications_active, t('Phone rings. Accept.')),
      step(2, Icons.receipt_long, t('Make the bill, or send a photo of yours.')),
      step(3, Icons.photo_camera, t('Pack. Send a photo of the tyres.')),
      step(4, Icons.pin, t('Give the tyres. Type the code.')),
      const SizedBox(height: 8),
      Btn(t('I understand'), kind: Kind.white, small: true, onTap: store.seenGuide),
    ]));
  }
}
