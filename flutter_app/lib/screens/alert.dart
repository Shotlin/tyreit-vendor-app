import 'package:flutter/material.dart';
import '../core/alert.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'flows.dart';

/// Covers the whole app until the partner answers a new order or a stock
/// question, or says a change has been seen.
class OrderAlert extends StatefulWidget {
  final Alert alert;

  /// Opens the order's page.
  final void Function(String id) open;
  const OrderAlert(this.alert, {super.key, required this.open});
  @override
  State<OrderAlert> createState() => _OrderAlertState();
}

class _OrderAlertState extends State<OrderAlert> {
  bool saying = false, busy = false;

  // Answering removes this page, so what follows must not depend on it.
  Future<void> accept(PartnerOrder o) async {
    final open = widget.open, id = o.id;
    setState(() => busy = true);
    final asking = o.status == PartStatus.awaitingConfirmation;
    final ok = asking
        ? await act('yes:$id', (k) => store.api.confirmStockCheck(k, id, true), done: t('Thank you. We will ring if the customer pays.'))
        : await act('accept:$id', (k) => store.api.accept(k, id), done: t('Accepted. Now make your bill.'));
    if (ok && asking) await answerStockEvents(id);
    if (mounted) setState(() => busy = false);
    if (ok && !asking) open(id);
  }

  Future<void> seen(PartnerEvent e) async {
    final open = widget.open, order = widget.alert.order;
    setState(() => busy = true);
    final ok = await act('seen:${e.id}', (_) => store.api.ackEvent(e.id));
    if (mounted) setState(() => busy = false);
    // Straight on to the order when there is something to do with it.
    if (ok && order != null && (e.kind == EventKind.orderChanged || store.returnFor(order.id) != null)) open(order.id);
  }

  void later() => store.silence(widget.alert.key);

  @override
  Widget build(BuildContext context) {
    final event = widget.alert.event, o = widget.alert.order;
    final number = o?.orderNumber ?? event?.orderNumber ?? '';
    final asking = event == null && o!.status == PartStatus.awaitingConfirmation;
    final title = switch (event?.kind) {
      EventKind.orderCancelled => t('ORDER CANCELLED'),
      EventKind.orderChanged => t('ORDER CHANGED'),
      EventKind.changeRequest => t('RETURN OR CHANGE'),
      _ => asking ? t('DO YOU HAVE THESE?') : t('NEW ORDER'),
    };
    final explain = switch (event?.kind) {
      EventKind.orderCancelled => t('Order {id} is cancelled. Do not send these tyres.', {'id': number}),
      EventKind.orderChanged => t('The customer changed order {id}. This is what they want now.', {'id': number}),
      EventKind.changeRequest => o != null && store.returnFor(o.id) != null
          ? t('Approved on order {id}. The customer brings the old tyre. Take it back.', {'id': number})
          : t('The customer of order {id} asked to return or change a tyre. Tyre It will call you.', {'id': number}),
      _ => asking ? t('The customer pays only after you say yes.') : null,
    };
    final actions = <Widget>[
      if (event != null) ...[
        Btn(event.kind == EventKind.orderCancelled ? t('OK, I will not send it') : t('OK, I have seen this'), kind: Kind.green, icon: Icons.check, busy: busy, onTap: () => seen(event)),
      ] else ...[
        Btn(o!.lines.length == 1 && o.units == 1 ? t('Yes, I have it. Accept') : t('Yes, I have all {n}. Accept', {'n': o.units}), kind: Kind.green, icon: Icons.check, busy: busy, onTap: () => accept(o)),
        const SizedBox(height: 10),
        Btn(t('I cannot take this'), kind: Kind.white, onTap: busy ? null : () => setState(() => saying = true)),
      ],
      TextButton(
          onPressed: later,
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: Text(t('Stop ringing, look later'), style: ts(17, w: 650, c: C.white))),
    ];
    return Material(
        color: event?.kind == EventKind.orderCancelled ? C.rubber : C.redDeep,
        child: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: saying
                            ? ListView(children: [
                                Row(children: [
                                  IconButton(onPressed: () => setState(() => saying = false), tooltip: t('Back'), color: C.white, iconSize: 32, icon: const AppIcon(Icons.arrow_back)),
                                  Expanded(child: Text(t('Why not?'), style: ts(28, w: 800, c: C.white))),
                                ]),
                                const SizedBox(height: 12),
                                Box(color: C.butter, child: RejectReasons(o!)),
                              ])
                            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Semantics(liveRegion: true, child: FittedBox(fit: BoxFit.scaleDown, child: Text(title, textAlign: TextAlign.center, style: ts(32, w: 800, c: C.white)))),
                                if (event == null && o!.acceptBy != null)
                                  Every((_) {
                                    final left = o.acceptBy!.difference(store.now());
                                    return Text(left.isNegative ? t('Time is over. Answer now.') : t('Answer in {time}', {'time': countdown(left)}), textAlign: TextAlign.center, style: ts(24, w: 700, c: C.marigold, tab: true));
                                  }),
                                const SizedBox(height: 10),
                                Expanded(
                                    child: ListView(children: [
                                  if (explain != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(explain, textAlign: TextAlign.center, style: ts(19, c: C.white))),
                                  // On an approved return, only the tyre coming back matters.
                                  if (event?.kind == EventKind.changeRequest && o != null && store.returnFor(o.id) != null)
                                    ReturnDetails(store.returnFor(o.id)!)
                                  else if (o != null) Box(child: Column(children: [for (final l in o.lines) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: LineRow(l, pic: 72))])),
                                  if (event == null) ...[
                                    const SizedBox(height: 10),
                                    Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      if (!store.helper) Fact(t('You get'), rupees(o!.netPayablePaise), icon: Icons.currency_rupee),
                                      Fact(t('Keep ready'), readyByText(o!, store.now()), icon: Icons.alarm),
                                      Fact(t('How it goes'), wayText(o), icon: wayIcon(o)),
                                    ])),
                                  ],
                                ])),
                                const SizedBox(height: 8),
                                ValueListenableBuilder(
                                    valueListenable: Alarm.blocked,
                                    builder: (_, blocked, _) => blocked && store.sound ? Padding(padding: const EdgeInsets.only(bottom: 8), child: Btn(t('Tap to hear the ring'), kind: Kind.dark, small: true, icon: Icons.volume_up, onTap: Alarm.start)) : const SizedBox()),
                                ...actions,
                              ]))))));
  }
}
