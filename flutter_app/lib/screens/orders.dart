import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'bill.dart';
import 'common.dart';
import 'flows.dart';
import 'today.dart';

class Orders extends StatefulWidget {
  const Orders({super.key});
  @override
  State<Orders> createState() => _OrdersState();
}

class _OrdersState extends State<Orders> {
  bool old = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        bool current(PartnerOrder o) => o.open || store.unseenFor(o.id) != null;
        final open = store.orders.where(current).toList()..sort((a, b) => a.due.compareTo(b.due));
        final past = store.orders.where((o) => !current(o)).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        Widget tab(String text, bool value) => Expanded(child: Btn(text, small: true, kind: old == value ? Kind.dark : Kind.white, onTap: () => setState(() => old = value)));
        return Screen(children: [
          const SizedBox(height: 8),
          Row(children: [tab('${t('Open')} (${open.length})', false), const SizedBox(width: 8), tab(t('Finished'), true)]),
          gap,
          if ((old ? past : open).isEmpty) Box(child: Text(old ? t('No finished orders yet.') : t('No open orders.'), textAlign: TextAlign.center, style: ts(19, c: C.mute))),
          if (old)
            for (final o in past) ...[
              Box(
                  onTap: () => context.push('/order/${o.id}'),
                  label: t('Order {id}', {'id': o.orderNumber}),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [stageTag(o), const SizedBox(width: 8), Expanded(child: Text('${o.orderNumber} · ${day(o.createdAt, store.now())}', textAlign: TextAlign.end, style: ts(15, c: C.mute, tab: true)))]),
                    const SizedBox(height: 6),
                    for (final l in o.lines) LineRow(l, pic: 48),
                    if (o.delivered && !store.helper) Text(t('You get {money}', {'money': rupees(o.netPayablePaise)}), style: ts(17, w: 700, c: C.leaf)),
                  ])),
              gap,
            ]
          else
            for (final o in open) ...[JobCard(o), gap],
        ]);
      });
}

class OrderPage extends StatelessWidget {
  final String id;
  const OrderPage(this.id, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final o = store.order(id);
        if (o == null) return store.data == null ? const Loading() : Center(child: Text(t('Order not found.'), style: ts(20)));
        final step = nextStep(o);
        final to = o.destination;
        final delivering = o.way == Way.youDeliver && (o.status == PartStatus.accepted || o.status == PartStatus.ready || o.status == PartStatus.inTransit);
        final phone = o.billing?.phone;
        // Someone else finishes it from here.
        final note = switch (o.status) {
          PartStatus.ready when o.way == Way.fittedHere => t('Tyres are ready. Tyre It takes it from here.'),
          PartStatus.inTransit when o.way != Way.youDeliver => t('Tyres are on the way. Nothing more to do.'),
          PartStatus.reserved => t('Tyres are held. Wait until the customer pays.'),
          _ => null,
        };
        return Screen(
            bottom: step == null ? null : Btn(step.label, icon: step.icon, kind: step.kind, onTap: answeredOnAlert(o) ? () => showAlert(o) : () => doNext(context, o)),
            children: [
              Head(t('Order {id}', {'id': o.orderNumber})),
              Row(children: [stageTag(o), const SizedBox(width: 8), if (o.open && o.sameDay) Tag(t('Same day'), bg: C.marigold, icon: Icons.bolt)]),
              gap,
              if (note != null) ...[Box(color: C.mint, child: Text(note, style: ts(19, w: 650, c: C.maroon))), gap],
              if (store.returnFor(o.id) case final back?) ...[ReturnDetails(back), gap],
              Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final l in o.lines) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: LineRow(l, pic: 84)),
                const Divider(color: C.line, thickness: 2),
                if (!store.helper) Fact(t('You get'), rupees(o.netPayablePaise), icon: Icons.currency_rupee),
                if (o.open) Fact(t('Keep ready'), readyByText(o, store.now()), icon: Icons.alarm),
                Fact(t('How it goes'), wayText(o), icon: wayIcon(o)),
              ])),
              if (delivering) ...[
                gap,
                Box(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Fact(t('Deliver to'), [o.billing?.name, to.address].nonNulls.join('\n'), icon: Icons.place),
                  const SizedBox(height: 6),
                  if (to.lat != null && to.lng != null) Btn(t('Open the customer’s location'), icon: Icons.map, kind: Kind.dark, small: true, onTap: () => openUrl(context, 'https://maps.google.com/?q=${to.lat},${to.lng}')),
                  if (phone != null) ...[const SizedBox(height: 8), Btn(t('Call the customer'), icon: Icons.call, kind: Kind.white, small: true, onTap: () => openUrl(context, 'tel:${phone.replaceAll(' ', '')}'))],
                ])),
              ],
              if (o.status != PartStatus.rejected && o.status != PartStatus.cancelled) ...[gap, _Steps(o)],
              if (needsBill(o) && o.status != PartStatus.accepted) ...[gap, Btn(t('Add your bill'), icon: Icons.receipt_long, kind: Kind.white, small: true, onTap: () => billSheet(context, o))],
              if (o.invoiceUploaded) BillShare(o.id, key: ValueKey(o.id)),
              gap,
              if (!store.helper) Btn(t('Problem with this order'), icon: Icons.support_agent, kind: Kind.quiet, small: true, onTap: () => ticketSheet(context, t('Order {id}', {'id': o.orderNumber}), topic: 'order', orderId: o.orderId.isEmpty ? null : o.orderId)),
            ]);
      });
}

class _Steps extends StatelessWidget {
  final PartnerOrder o;
  const _Steps(this.o);
  @override
  Widget build(BuildContext context) {
    final accepted = o.status != PartStatus.awaitingConfirmation && o.status != PartStatus.reserved && o.status != PartStatus.placed;
    final ready = o.status == PartStatus.ready || o.status == PartStatus.inTransit || o.delivered;
    final given = o.delivered || (o.status == PartStatus.inTransit && o.way != Way.youDeliver);
    final last = switch (o.way) {
      Way.runnerCollects => t('Give the tyres to the runner'),
      Way.fittedHere => t('Tyre It fits them'),
      _ => t('Give tyres, type the code'),
    };
    final steps = [(t('Accept the order'), accepted), (t('Add your bill'), o.invoiceUploaded), (t('Pack and take a photo'), ready), (last, given)];
    final now = steps.indexWhere((s) => !s.$2);
    return Box(child: Column(children: [
      for (final (i, s) in steps.indexed)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(label: s.$2 ? t('Done') : t('Not done'), child: CircleAvatar(radius: 16, backgroundColor: s.$2 ? C.leaf : i == now ? C.red : C.line, child: s.$2 ? const Icon(Icons.check, color: C.white, size: 20) : Text('${i + 1}', style: ts(17, w: 800, c: i == now ? C.white : C.mute)))),
              const SizedBox(width: 12),
              Expanded(child: Text(s.$1, style: ts(18, w: i == now ? 750 : 550, c: C.maroon))),
            ])),
    ]));
  }
}
