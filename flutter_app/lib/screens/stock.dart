import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../core/csv.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'flows.dart';
import 'money.dart';
import 'today.dart';

String confirmedText(StockItem s, DateTime now) {
  final d = now.difference(s.stockUpdatedAt).inDays;
  return d <= 0 ? t('Checked today') : d == 1 ? t('Checked yesterday') : t('Checked {n} days ago', {'n': d});
}

class StockPage extends StatefulWidget {
  const StockPage({super.key});
  @override
  State<StockPage> createState() => _StockState();
}

class _StockState extends State<StockPage> {
  String query = '';

  /// null shows all; 'tube' shows tubes.
  String? filter;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        final q = query.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        bool match(StockItem s) =>
            (filter == null || (filter == 'tube' ? s.type == ProductType.tube : s.segment.wire == filter && s.type == ProductType.tyre)) &&
            (q.isEmpty || '${s.brandName}${s.name}${s.size}'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '').contains(q));
        final list = store.stock.where(match).toList();
        final stale = store.stock.where((s) => s.stale).length;
        Widget chip(String text, String? value) => Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
                label: Text(text, style: ts(17, w: 700, c: filter == value ? C.butter : C.maroon)),
                selected: filter == value,
                showCheckmark: false,
                selectedColor: C.maroon,
                backgroundColor: C.white,
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                onSelected: (_) => setState(() => filter = value)));
        return Screen(children: [
          Head(t('My stock'), sub: t('Tap − or + when you sell or receive tyres.')),
          Btn(t('Sold at the counter'), icon: Icons.point_of_sale, small: true, onTap: () => context.push('/sell')),
          gap,
          TextField(onChanged: (v) => setState(() => query = v), style: ts(19, c: C.maroon), decoration: InputDecoration(hintText: t('Search size or name'), prefixIcon: const Icon(Icons.search, color: C.mute))),
          const SizedBox(height: 8),
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            chip(t('All'), null),
            for (final s in Segment.values) if (store.stock.any((i) => i.segment == s && i.type == ProductType.tyre)) chip(segmentName(s), s.wire),
            if (store.stock.any((i) => i.type == ProductType.tube)) chip(t('Tubes'), 'tube'),
          ])),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Btn(stale > 0 ? '${t('Check stock')} ($stale)' : t('Check stock'), kind: stale > 0 ? Kind.red : Kind.white, small: true, onTap: () => context.push('/check'))),
            const SizedBox(width: 8),
            Expanded(child: Btn(t('Update many'), kind: Kind.white, small: true, onTap: () => context.push('/bulk'))),
          ]),
          gap,
          if (list.isEmpty) Box(child: Text(t('Nothing found.'), textAlign: TextAlign.center, style: ts(19, c: C.mute))),
          for (final s in list) ...[_Row(s), gap],
          if (!store.helper) Btn(t('Add a tyre to my list'), icon: Icons.add, kind: Kind.white, small: true, onTap: () => context.push('/add')),
        ]);
      });
}

class _Row extends StatelessWidget {
  final StockItem s;
  const _Row(this.s);
  @override
  Widget build(BuildContext context) {
    final stale = s.stale;
    final name = '${skuTitle(s)} ${s.size}';
    return Box(
        padding: const EdgeInsets.all(12),
        onTap: () => itemSheet(context, s.offerId),
        label: name,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            TyrePic(s, size: 58),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.size, style: ts(21, w: 800, c: C.maroon, tab: true)),
              Text(skuTitle(s), style: ts(17, c: C.maroon)),
            ])),
            const Icon(Icons.chevron_right, color: C.mute),
          ]),
          if (conditionTag(s) != null) Padding(padding: const EdgeInsets.only(top: 4), child: conditionTag(s)!),
          if (offerTag(s.status) != null) Padding(padding: const EdgeInsets.only(top: 4), child: offerTag(s.status)!),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (s.free == 0) Text(t('NONE LEFT'), style: ts(16, w: 800, c: C.redDeep)),
              if (s.reserved > 0) Text(t('{n} held for orders', {'n': s.reserved}), style: ts(15, w: 650, c: C.leaf)),
              Text(confirmedText(s, store.now()), style: ts(15, w: stale ? 700 : 500, c: stale ? C.redDeep : C.mute)),
            ])),
            Stepper2(value: s.free, name: name, onChanged: (v) => store.setFree(s.offerId, v)),
          ]),
        ]));
  }
}

Tag? offerTag(OfferStatus s) => switch (s) {
      OfferStatus.active => null,
      OfferStatus.pendingApproval => Tag(t('Waiting for Tyre It to switch on'), bg: C.marigold),
      OfferStatus.paused => Tag(t('Paused. Not on sale.')),
      OfferStatus.rejected => Tag(t('Not approved'), bg: C.red, fg: C.white),
    };

Future<void> itemSheet(BuildContext context, String offerId) =>
    sheet(context, title: skuTitle(store.item(offerId)), builder: (_) => ListenableBuilder(listenable: store, builder: (c, _) => _Item(offerId)));

class _Item extends StatelessWidget {
  final String id;
  const _Item(this.id);

  @override
  Widget build(BuildContext context) {
    final s = store.item(id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        TyrePic(s, size: 96),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s.size, style: ts(28, w: 800, c: C.maroon, tab: true)),
          Text(segmentName(s.segment), style: ts(17, c: C.mute)),
          if (conditionTag(s) != null) conditionTag(s)!,
          if (offerTag(s.status) != null) offerTag(s.status)!,
        ])),
      ]),
      gap,
      Box(child: Column(children: [
        Text(t('On your shelf, free to sell'), style: ts(17, c: C.mute)),
        const SizedBox(height: 6),
        Stepper2(value: s.free, big: true, name: skuTitle(s), onChanged: (v) => store.setFree(id, v)),
        if (s.reserved > 0) Text(t('{n} more are held for orders', {'n': s.reserved}), style: ts(16, w: 650, c: C.leaf)),
        if (s.damaged > 0) Text(t('{n} damaged, kept aside', {'n': s.damaged}), style: ts(16, w: 650, c: C.redDeep)),
      ])),
      gap,
      if (!store.helper) Box(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Fact(t('You get for each'), rupees(s.netPricePaise), icon: Icons.currency_rupee),
        Fact(t('M.R.P. (printed price)'), rupees(s.mrpPaise), icon: Icons.sell),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: C.red,
            value: s.sellAtMrp,
            title: Text(t('Sell at M.R.P.'), style: ts(19, w: 700, c: C.maroon)),
            subtitle: Text(s.sellAtMrp ? t('Customers see no discount on this tyre.') : t('Customers see a discounted price set by Tyre It.'), style: ts(15, c: C.mute)),
            onChanged: (v) => run(() => store.api.updateStock(id, sellAtMrp: v))),
        if (s.proposedNetPricePaise != null) Tag(t('New price asked: {money}. Waiting for Tyre It.', {'money': rupees(s.proposedNetPricePaise!)}), bg: C.marigold),
        const SizedBox(height: 8),
        Btn(t('Ask for a new price'), kind: Kind.quiet, small: true, icon: Icons.edit, onTap: () => _number(context, title: t('Your new price for each'), hint: '${s.netPricePaise ~/ 100}', button: t('Send to Tyre It'), onDone: (n) => run(() => store.api.updateStock(id, proposedNetPricePaise: n * 100), done: t('Sent to Tyre It.')))),
      ])),
      gap,
      Btn(t('Some are damaged'), kind: Kind.white, small: true, icon: Icons.report_problem, onTap: s.free == 0 ? null : () => _number(context, title: t('How many are damaged?'), hint: '1', max: s.free, button: t('Keep them aside'), onDone: (n) async => store.markDamaged(id, n))),
    ]);
  }
}

/// A sheet that asks for one number.
Future<void> _number(BuildContext context, {required String title, required String hint, required String button, int max = 999999, required Future<void> Function(int) onDone}) {
  var value = '';
  return sheet(context,
      title: title,
      builder: (c) => StatefulBuilder(builder: (c, set) {
            final n = int.tryParse(value);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(autofocus: true, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)], onChanged: (v) => set(() => value = v), style: ts(30, w: 800, c: C.maroon), decoration: InputDecoration(hintText: hint)),
              gap,
              Btn(button, onTap: n == null || n <= 0 || n > max ? null : () async {
                    Navigator.pop(c);
                    await onDone(n);
                  }),
            ]);
          }));
}

/// One tyre per screen: "Do you have 8?" Yes, or set the right number.
class CheckStock extends StatefulWidget {
  const CheckStock({super.key});
  @override
  State<CheckStock> createState() => _CheckState();
}

class _CheckState extends State<CheckStock> {
  List<String>? ids;
  int at = 0;
  int? count;

  void next() => setState(() {
        at++;
        count = null;
      });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        // The stale ones; if all are fresh, everything, so the partner can still walk the shelf.
        ids ??= () {
          final stale = [for (final s in store.stock) if (s.stale) s.offerId];
          return stale.isEmpty ? [for (final s in store.stock) s.offerId] : stale;
        }();
        final list = ids!;
        if (at >= list.length) {
          return Screen(children: [
            const SizedBox(height: 40),
            const Icon(Icons.check_circle, size: 96, color: C.leaf),
            Head(t('Stock is up to date')),
            Btn(t('Back to my work'), onTap: () => context.go('/')),
          ]);
        }
        final s = store.item(list[at]);
        final value = count ?? s.free;
        return Screen(children: [
          Head(t('{n} of {total}', {'n': at + 1, 'total': list.length}), sub: t('Count these on your shelf.')),
          LinearProgressIndicator(value: at / list.length, minHeight: 8, borderRadius: BorderRadius.circular(8), color: C.leaf, backgroundColor: C.line),
          gap,
          Box(child: Column(children: [
            TyrePic(s, size: 150),
            Text(s.size, style: ts(32, w: 800, c: C.maroon, tab: true)),
            Text(skuTitle(s), style: ts(20, c: C.maroon)),
            if (conditionTag(s) != null) conditionTag(s)!,
            const SizedBox(height: 12),
            Stepper2(value: value, big: true, name: skuTitle(s), onChanged: (v) => setState(() => count = v)),
            if (s.reserved > 0) Text(t('Do not count the {n} held for orders.', {'n': s.reserved}), textAlign: TextAlign.center, style: ts(16, w: 650, c: C.redDeep)),
          ])),
          gap,
          Btn(value == s.free ? t('Yes, I have {n}', {'n': value}) : t('Save {n}', {'n': value}), kind: Kind.green, icon: Icons.check, onTap: () {
            value == s.free ? store.confirmStock(s.offerId) : store.countFree(s.offerId, value);
            next();
          }),
          gap,
          Btn(t('Skip this one'), kind: Kind.quiet, small: true, onTap: next),
        ]);
      });
}

/// Many at once: send yourself the list, fill the last column, pick the file.
class BulkStock extends StatefulWidget {
  const BulkStock({super.key});

  /// Lets tests supply a file.
  static Future<String?> Function()? fakeFile;
  @override
  State<BulkStock> createState() => _BulkState();
}

class _BulkState extends State<BulkStock> {
  ({Map<String, int> changes, List<int> badRows})? read;

  Future<void> download() => shareCsv(context, 'tyre-stock.csv', stockCsv(store.stock));

  Future<void> upload() async {
    try {
      String? text;
      if (BulkStock.fakeFile != null) {
        text = await BulkStock.fakeFile!();
      } else {
        final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['csv', 'txt']);
        if (f != null) text = utf8.decode(await f.readAsBytes(), allowMalformed: true);
      }
      if (text != null && mounted) setState(() => read = readStockCsv(text!, store.stock));
    } catch (_) {
      if (mounted) toast(context, t('This file could not be read.'), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        final r = read;
        return Screen(children: [
          Head(t('Update many at once'), sub: t('For a computer or Excel. For a few tyres, use − and + instead.')),
          Box(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t('1. Get your list'), style: ts(20, w: 750, c: C.maroon)),
            const SizedBox(height: 8),
            Btn(t('Get my stock list'), icon: Icons.download, kind: Kind.white, small: true, onTap: download),
            const SizedBox(height: 16),
            Text(t('2. Change only the “count” column and save'), style: ts(20, w: 750, c: C.maroon)),
            const SizedBox(height: 16),
            Text(t('3. Send the file back'), style: ts(20, w: 750, c: C.maroon)),
            const SizedBox(height: 8),
            Btn(t('Choose the file'), icon: Icons.upload_file, kind: r == null ? Kind.red : Kind.white, small: true, onTap: upload),
          ])),
          if (r != null) ...[
            gap,
            Box(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(r.changes.isEmpty ? t('Nothing changes.') : t('These will change'), style: ts(20, w: 750, c: C.maroon)),
              for (final e in r.changes.entries) Fact('${skuTitle(store.bySku(e.key)!)} ${store.bySku(e.key)!.size}', '${store.bySku(e.key)!.free} → ${e.value}'),
              if (r.badRows.isNotEmpty) Tag(t('Rows we could not read: {rows}', {'rows': r.badRows.join(', ')}), bg: C.marigold),
              if (r.changes.isNotEmpty) ...[
                gap,
                Btn(t('Yes, change them'), kind: Kind.green, icon: Icons.check, onTap: () {
                  store.setMany(r.changes);
                  toast(context, t('Stock updated.'));
                  context.go('/stock');
                }),
              ],
            ])),
          ],
        ]);
      });
}
