import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/phone.dart';
import '../core/store.dart';
import '../core/tyre_reader.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'flows.dart';
import 'today.dart';

/// A sale across the counter: tap the tyre, press Sold.
class SellPage extends StatefulWidget {
  const SellPage({super.key});
  @override
  State<SellPage> createState() => _SellState();
}

class _SellState extends State<SellPage> {
  final search = TextEditingController();
  final basket = <String, int>{};

  /// A barcode nobody has named yet; the next tyre tapped gets it.
  String? newCode;
  Future<List<CounterSale>>? sales;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void reload() => setState(() {
        sales = store.api.salesToday();
      });

  static String flat(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  void put(StockItem s, int n) => setState(() {
        n <= 0 ? basket.remove(s.offerId) : basket[s.offerId] = n > s.onHand ? s.onHand : n;
      });

  Future<void> tapTyre(StockItem s) async {
    put(s, (basket[s.offerId] ?? 0) + 1);
    search.clear();
    final code = newCode;
    if (code != null) {
      newCode = null;
      try {
        await store.api.linkBarcode(code, s.offerId);
        if (mounted) toast(context, t('Barcode saved for this tyre.'));
      } on ApiException catch (e) {
        toast(null, errorText(e.code), bad: true);
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> useCode(String code) async {
    try {
      final offer = await store.api.barcode(code);
      if (!mounted) return;
      final s = store.stock.where((s) => s.offerId == offer).firstOrNull;
      if (s != null) {
        search.clear();
        put(s, (basket[s.offerId] ?? 0) + 1);
      } else {
        setState(() {
          newCode = code;
          search.clear();
        });
      }
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
  }

  Future<void> scan() async {
    final code = await scanCode();
    if (code != null && mounted) await useCode(code);
  }

  Future<void> photo() async {
    try {
      final marks = await readTyre();
      if (marks == null || !mounted) return;
      if (marks.size == null) return toast(context, t('Could not read the size. Type it instead.'), bad: true);
      setState(() => search.text = marks.size!);
    } catch (_) {
      if (mounted) toast(context, t('This phone could not open it.'), bad: true);
    }
  }

  /// A long number typed (or sent by a barcode gun) that names no tyre is a barcode.
  void submitted(String text) {
    final code = text.trim();
    if (RegExp(r'^[0-9]{6,}$').hasMatch(code)) useCode(code);
  }

  Future<void> sold() async {
    final items = Map<String, int>.of(basket);
    setState(basket.clear);
    store.sell(items);
    toast(context, t('Sold. Your stock is updated.'));
    await store.refresh();
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (store.data == null) return const Loading();
        final q = flat(search.text);
        final found = store.stock.where((s) => s.onHand > 0 && (q.isEmpty || flat('${s.brandName}${s.name}${s.size}').contains(q))).toList();
        // What is already in the basket stays in sight.
        final list = [...store.stock.where((s) => basket.containsKey(s.offerId)), ...found.where((s) => !basket.containsKey(s.offerId))];
        final count = basket.values.fold(0, (a, b) => a + b);
        final over = basket.entries.any((e) => e.value > store.item(e.key).free);
        return Screen(
            bottom: count == 0 ? null : Btn(count == 1 ? t('Sold 1 tyre') : t('Sold {n} tyres', {'n': count}), icon: Icons.check, kind: Kind.green, onTap: sold),
            children: [
              Head(t('Sold at the counter'), sub: t('Tap the tyre, then press Sold.')),
              TextField(
                  controller: search,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: submitted,
                  style: ts(19, c: C.maroon),
                  decoration: InputDecoration(hintText: t('Search size or name'), prefixIcon: const Icon(Icons.search, color: C.mute))),
              if (phone.android) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Btn(t('Scan barcode'), kind: Kind.white, small: true, icon: Icons.qr_code_scanner, onTap: scan)),
                  const SizedBox(width: 8),
                  Expanded(child: Btn(t('Read size'), kind: Kind.white, small: true, icon: Icons.center_focus_strong, onTap: photo)),
                ]),
              ],
              gap,
              if (newCode != null) ...[
                Box(color: C.marigold, child: Text(t('New barcode. Tap the tyre it is on; next time it is found by itself.'), style: ts(17, w: 700, c: C.maroon))),
                gap,
              ],
              if (over) ...[
                Box(color: C.blush, child: Text(t('Some of these are kept for an order. Tell Tyre It if you cannot send it.'), style: ts(17, w: 700, c: C.redDeep))),
                gap,
              ],
              if (list.isEmpty) Box(child: Text(t('Nothing found.'), textAlign: TextAlign.center, style: ts(19, c: C.mute))),
              for (final s in list.take(q.isEmpty ? 8 : 30)) ...[_tyre(s), const SizedBox(height: 8)],
              gap,
              FutureBuilder(
                  future: sales,
                  builder: (context, snap) {
                    final today = snap.data ?? const <CounterSale>[];
                    if (today.isEmpty) return const SizedBox.shrink();
                    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(t('Sold today'), style: ts(21, w: 750, c: C.maroon)),
                      const SizedBox(height: 8),
                      for (final sale in today) ...[_sale(sale), const SizedBox(height: 8)],
                    ]);
                  }),
            ]);
      });

  Widget _tyre(StockItem s) {
    final n = basket[s.offerId] ?? 0;
    return Box(
        color: n > 0 ? C.mint : C.white,
        onTap: n == 0 ? () => tapTyre(s) : null,
        label: n == 0 ? '${s.brandName} ${s.name} ${s.size}' : null,
        child: Row(children: [
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.size, style: ts(21, w: 800, c: C.maroon, tab: true)),
            Text('${s.brandName} ${s.name}', style: ts(16, c: C.maroon)),
            Text(t('{n} in shop', {'n': s.onHand}), style: ts(15, c: C.mute)),
          ])),
          if (n == 0) const Icon(Icons.add_circle, color: C.red, size: 36) else Stepper2(value: n, min: 0, max: s.onHand, name: s.size, onChanged: (v) => put(s, v)),
        ]));
  }

  Widget _sale(CounterSale sale) => Box(
          child: Row(children: [
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final i in sale.items) Text('${i.qty} × ${i.name} ${i.size}', style: ts(17, w: 700, c: sale.undone ? C.mute : C.maroon)),
          Text([clock(sale.at), ?sale.by, if (sale.undone) t('Taken back')].join(' · '), style: ts(15, c: C.mute)),
        ])),
        if (sale.canUndo && !sale.undone)
          TextButton(
              onPressed: () async {
                if (await act('undo:${sale.id}', (k) => store.api.undoSale(k, sale.id), done: t('Put back in stock.')) && mounted) reload();
              },
              child: Text(t('Undo'), style: ts(17, w: 800, c: C.red))),
      ]));
}
