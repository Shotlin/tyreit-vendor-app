import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'flows.dart';
import 'today.dart';

Tag payoutTag(SettlementStatus s) => switch (s) {
      SettlementStatus.pending => Tag(t('Coming'), bg: C.marigold, icon: Icons.schedule),
      SettlementStatus.processing => Tag(t('Being sent'), bg: C.marigold, icon: Icons.schedule),
      SettlementStatus.settled => Tag(t('Paid to your bank'), bg: C.mint, fg: C.leaf, icon: Icons.check),
      SettlementStatus.reversed => Tag(t('Taken back'), bg: C.red, fg: C.white, icon: Icons.undo),
      SettlementStatus.failed => Tag(t('Failed. Call Tyre It.'), bg: C.red, fg: C.white, icon: Icons.priority_high),
    };

/// Why a payment waits, in plain words.
String holdWords(Settlement s) => switch (s.holdReason) {
      'invoice_missing' => t('Waiting for your bill'),
      'return_open' => t('Waiting: the customer asked for a return'),
      'no_bank_account' => t('Your bank account is not set up. Call Tyre It.'),
      'bank_failed' => t('The bank could not take it. Call Tyre It.'),
      'delayed' => t('Late. Tyre It is sending it.'),
      _ => s.holdText ?? '',
    };

/// When money still to come should arrive, or why it will not yet.
Widget? dueLine(Settlement s, DateTime now) {
  if (!s.coming) return null;
  if (s.holdReason != null) return Text(holdWords(s), style: ts(17, w: 750, c: C.redDeep));
  if (s.expectedOn == null) return null;
  return Text(t('Expected {date}', {'date': day(DateTime.parse(s.expectedOn!), now)}), style: ts(17, w: 700, c: C.leaf));
}

/// Saves or shares a CSV: the share sheet on a phone, a download on a computer.
Future<void> shareCsv(BuildContext context, String name, String csv) async {
  try {
    // The mark at the start lets Excel read Hindi and rupee signs.
    final bytes = utf8.encode('\uFEFF$csv');
    await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: 'text/csv')], fileNameOverrides: [name], downloadFallbackEnabled: true));
  } catch (_) {
    if (context.mounted) toast(context, t('This phone could not open it.'), bad: true);
  }
}

class Money extends StatefulWidget {
  const Money({super.key});
  @override
  State<Money> createState() => _MoneyState();
}

class _MoneyState extends State<Money> {
  bool bills = false, saving = false;

  Future<void> statement() async {
    setState(() => saving = true);
    try {
      final to = store.now();
      final csv = await store.api.statement(to.subtract(const Duration(days: 90)), to);
      if (mounted) await shareCsv(context, 'tyre-it-statement.csv', csv);
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        final list = store.data!.settlements;
        final coming = list.where((s) => s.coming).fold(0, (a, s) => a + s.amountPaise);
        final held = list.where((s) => s.coming && s.holdReason != null).fold(0, (a, s) => a + s.amountPaise);
        final account = store.partner.payoutAccountMasked;
        Widget tab(String text, bool value, IconData icon) => Expanded(child: Btn(text, icon: icon, small: true, kind: bills == value ? Kind.dark : Kind.white, onTap: () => setState(() => bills = value)));
        int rank(PartnerOrder o) => needsBill(o) ? 0 : 1;
        final billed = store.orders.where((o) => o.invoiceUploaded || needsBill(o)).toList()..sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : b.createdAt.compareTo(a.createdAt));
        return Screen(children: [
          const SizedBox(height: 8),
          Row(children: [tab(t('Payments'), false, Icons.account_balance_wallet), const SizedBox(width: 8), tab(t('Bills'), true, Icons.receipt_long)]),
          gap,
          if (!bills) ...[
            Box(color: C.mint, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('Money coming to you'), style: ts(18, c: C.maroon)),
              Text(rupees(coming), style: ts(44, w: 800, c: C.maroon, tab: true)),
              Text(
                  !store.partner.payoutReady || account == null ? t('Your bank account is not set up. Call Tyre It.') : t('To your bank account {account}', {'account': account}),
                  style: ts(16, c: C.mute)),
              if (held > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('{amount} of this is waiting. See why below.', {'amount': rupees(held)}), style: ts(17, w: 750, c: C.redDeep))),
            ])),
            gap,
            if (list.isEmpty) Box(child: Text(t('No payments yet.'), textAlign: TextAlign.center, style: ts(19, c: C.mute))),
            for (final s in list) ...[
              Box(
                  onTap: () => _detail(context, s),
                  label: t('Order {id}', {'id': s.orderNumber}),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Text(rupees(s.amountPaise), style: ts(26, w: 800, c: C.maroon, tab: true))), Text(day(s.settledAt ?? s.createdAt, store.now()), style: ts(16, c: C.mute))]),
                    Text(t('Order {id}', {'id': s.orderNumber}), style: ts(16, c: C.mute, tab: true)),
                    const SizedBox(height: 4),
                    payoutTag(s.status),
                    if (dueLine(s, store.now()) case final due?) Padding(padding: const EdgeInsets.only(top: 6), child: due),
                  ])),
              gap,
            ],
            if (list.isNotEmpty) Btn(t('Save last 3 months (CSV)'), icon: Icons.download, kind: Kind.white, small: true, busy: saving, onTap: statement),
          ] else ...[
            if (billed.isEmpty) Box(child: Text(t('No bills yet.'), textAlign: TextAlign.center, style: ts(19, c: C.mute))),
            for (final o in billed) ...[
              Box(
                  edge: needsBill(o) ? C.red : null,
                  onTap: needsBill(o) ? null : () => context.push('/order/${o.id}'),
                  label: t('Order {id}', {'id': o.orderNumber}),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('${t('Order {id}', {'id': o.orderNumber})} · ${rupees(o.invoiceAmountPaise)}', style: ts(19, w: 700, c: C.maroon, tab: true)),
                    if (needsBill(o)) ...[const SizedBox(height: 8), Btn(t('Add your bill'), icon: Icons.photo_camera, small: true, onTap: () => billSheet(context, o))] else Text(t('Bill sent'), style: ts(16, c: C.leaf)),
                  ])),
              gap,
            ],
          ],
        ]);
      });

  void _detail(BuildContext context, Settlement s) => sheet(context,
      title: t('Order {id}', {'id': s.orderNumber}),
      builder: (c) {
        Widget row(String text, int paise) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Text(text, style: ts(18, w: 650, c: C.maroon))),
              Text(rupees(paise), style: ts(19, w: 750, c: paise < 0 ? C.redDeep : C.maroon, tab: true)),
            ]));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          payoutTag(s.status),
          if (dueLine(s, store.now()) case final due?) Padding(padding: const EdgeInsets.only(top: 8), child: due),
          if (s.coming && s.holdReason == 'invoice_missing' && store.order(s.partId) != null && needsBill(store.order(s.partId)!)) ...[
            gap,
            Btn(t('Add your bill'), icon: Icons.receipt_long, onTap: () => billSheet(c, store.order(s.partId)!)),
          ],
          gap,
          Box(child: Column(children: [
            row(t('Order money'), s.netPaise),
            if (s.adjustmentPaise != 0) row(t('Tax or refund change'), s.adjustmentPaise),
            const Divider(color: C.line, thickness: 2),
            Row(children: [Expanded(child: Text(t('Total'), style: ts(20, w: 750, c: C.maroon))), Text(rupees(s.amountPaise), style: ts(24, w: 800, c: C.maroon, tab: true))]),
          ])),
          if (s.reference != null) ...[gap, Fact(t('Bank reference number'), s.reference!, icon: Icons.tag)],
          gap,
          Btn(t('Something is wrong'), icon: Icons.support_agent, kind: Kind.quiet, small: true, onTap: () => ticketSheet(c, t('Payment for order {id}', {'id': s.orderNumber}), topic: 'payment')),
        ]);
      });
}
