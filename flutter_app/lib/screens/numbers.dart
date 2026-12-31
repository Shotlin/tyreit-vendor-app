import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';

Future<void> numbersPage(BuildContext context) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const NumbersPage()));

/// The server's sentence, in the dealer's language. A kind this app does not
/// know is shown in the server's own words.
String insightWords(Insight i) {
  final v = i.values;
  final tyre = '${v['name']} ${v['size']}';
  return switch (i.code) {
    'running_out' => v['free'] == 0
        ? t('{tyre} is finished.', {'tyre': tyre})
        : v['daysLeft'] == null
            ? t('{tyre}: only {free} left.', {'tyre': tyre, 'free': '${v['free']}'})
            : t('{tyre}: only {free} left, about {days} days of sales.', {'tyre': tyre, 'free': '${v['free']}', 'days': '${v['daysLeft']}'}),
    'asked_but_none' => v['customers'] == 1 ? t('1 customer is waiting for {tyre}.', {'tyre': tyre}) : t('{n} customers are waiting for {tyre}.', {'n': '${v['customers']}', 'tyre': tyre}),
    'could_not_supply' => t('You could not supply {n} tyres in the last {days} days.', {'n': '${v['tyres']}', 'days': '${v['days']}'}),
    'answer_time' => t('You usually answer an order in {n} minutes.', {'n': '${v['minutes']}'}),
    'on_time' => t('{percent}% of your orders were on time.', {'percent': '${v['percent']}'}),
    'top_seller' => t('Your best seller: {tyre}, {sold} sold in {days} days.', {'tyre': tyre, 'sold': '${v['sold']}', 'days': '${v['days']}'}),
    'nothing_yet' => t('Nothing to report yet. Your numbers appear as you sell.'),
    _ => i.text,
  };
}

class NumbersPage extends StatefulWidget {
  const NumbersPage({super.key});
  @override
  State<NumbersPage> createState() => _NumbersState();
}

class _NumbersState extends State<NumbersPage> {
  late Future<ShopNumbers> load = store.api.numbers();

  Widget _list(String title, List<(String, String)> rows) => rows.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: ts(20, w: 750, c: C.maroon)),
            for (final (tyre, value) in rows)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(children: [Expanded(child: Text(tyre, style: ts(16, c: C.maroon))), const SizedBox(width: 10), Text(value, style: ts(16, w: 800, c: C.maroon, tab: true))])),
          ])));

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: C.butter,
      appBar: pageBar(context, t('My shop’s numbers')),
      body: FutureBuilder(
          future: load,
          builder: (context, s) {
            final n = s.data;
            if (s.hasError) {
              final e = s.error;
              return Center(
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(errorText(e is ApiException ? e.code : ApiCode.other), textAlign: TextAlign.center, style: ts(19, c: C.maroon)),
                        gap,
                        Btn(t('Try again'), onTap: () => setState(() {
                              load = store.api.numbers();
                            })),
                      ])));
            }
            if (n == null) return const Center(child: CircularProgressIndicator(color: C.red));
            return Screen(children: [
              Text(t('The last {days} days in your shop.', {'days': '${n.days}'}), style: ts(17, c: C.mute)),
              gap,
              for (final i in n.sentences) ...[
                Box(
                    color: i.tone == 'good' ? C.mint : i.tone == 'warn' ? C.blush : C.white,
                    child: Row(children: [
                      Icon(i.tone == 'good' ? Icons.thumb_up : i.tone == 'warn' ? Icons.priority_high : Icons.insights, color: i.tone == 'good' ? C.leaf : C.redDeep, size: 30),
                      const SizedBox(width: 12),
                      Expanded(child: Text(insightWords(i), style: ts(18, w: 700, c: C.maroon))),
                    ])),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 6),
              _list(t('Running out'), [for (final r in n.runningOut) ('${r.name} ${r.size}', t('{n} left', {'n': '${r.free}'}))]),
              _list(t('Best sellers'), [for (final r in n.topSellers) ('${r.name} ${r.size}', t('{n} sold', {'n': '${r.sold}'}))]),
              _list(t('Asked for, but you had none'), [for (final r in n.missed) ('${r.name} ${r.size}', '${r.waiting + r.refused}')]),
            ]);
          }));
}
