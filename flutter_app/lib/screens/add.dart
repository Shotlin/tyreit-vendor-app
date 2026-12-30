import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'flows.dart';

/// Offer a tyre of your brand that is not on your list yet. Tyre It switches it on.
class AddTyre extends StatefulWidget {
  const AddTyre({super.key});
  @override
  State<AddTyre> createState() => _AddState();
}

class _AddState extends State<AddTyre> {
  List<CatalogItem>? found;
  ApiCode? failed;
  String query = '';
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    search('');
  }

  Future<void> search(String q) async {
    query = q;
    final mine = ++_asked;
    try {
      final list = await store.api.catalog(q.trim());
      if (mounted && mine == _asked) {
        setState(() {
          found = list.where((c) => !c.offered).toList();
          failed = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted && mine == _asked) setState(() => failed = e.code);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(children: [
        Head(t('Add a tyre'), sub: t('Find the size printed on the tyre.')),
        TextField(onChanged: search, style: ts(19, c: C.maroon), decoration: InputDecoration(hintText: t('Search size or name'), prefixIcon: const Icon(Icons.search, color: C.mute))),
        gap,
        if (failed != null) ...[
          Box(child: Text(failed == ApiCode.offline ? t('No internet') : errorText(failed!), textAlign: TextAlign.center, style: ts(19, c: C.redDeep))),
          gap,
          Btn(t('Try again'), onTap: () => search(query)),
        ] else if (found == null)
          const Center(child: Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator(color: C.red)))
        else ...[
          if (found!.isEmpty) Box(child: Text(t('Nothing found.'), textAlign: TextAlign.center, style: ts(19, c: C.mute))),
          for (final c in found!) ...[
            Box(
                onTap: () => sheet(context, title: c.size, builder: (_) => _Offer(c, onSent: () => search(query))),
                label: '${c.brandName} ${c.name} ${c.size}',
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.size, style: ts(21, w: 800, c: C.maroon, tab: true)),
                    Text('${c.brandName} ${c.name}', style: ts(17, c: C.maroon)),
                    Text(t('M.R.P. {money}', {'money': rupees(c.mrpPaise)}), style: ts(15, c: C.mute)),
                  ])),
                  const Icon(Icons.add_circle, color: C.red, size: 36),
                ])),
            gap,
          ],
          TextButton(onPressed: () => ticketSheet(context, t('Add a new tyre to my list')), child: Text(t('Not here? Ask Tyre It'), style: ts(18, w: 700, c: C.red))),
        ],
      ]);
}

class _Offer extends StatefulWidget {
  final CatalogItem item;
  final VoidCallback onSent;
  const _Offer(this.item, {required this.onSent});
  @override
  State<_Offer> createState() => _OfferState();
}

class _OfferState extends State<_Offer> {
  final price = TextEditingController(), retreader = TextEditingController(), note = TextEditingController();
  int count = 1;
  bool busy = false;

  @override
  void dispose() {
    price.dispose();
    retreader.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> send() async {
    setState(() => busy = true);
    final c = widget.item, old = c.condition != Condition.brandNew;
    final ok = await run(
        () => store.api.addOffer(
            productId: c.productId,
            netPricePaise: int.parse(price.text) * 100,
            onHand: count,
            retreader: old ? retreader.text.trim() : null,
            inspectionNote: old ? note.text.trim() : null),
        done: t('Sent. Tyre It will check and switch it on.'));
    if (!mounted) return;
    if (ok) {
      widget.onSent();
      Navigator.pop(context);
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.item, old = c.condition != Condition.brandNew;
    final ready = (int.tryParse(price.text) ?? 0) > 0 && (!old || (retreader.text.trim().isNotEmpty && note.text.trim().isNotEmpty));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${c.brandName} ${c.name}', style: ts(20, w: 700, c: C.maroon)),
      Text(t('M.R.P. {money}', {'money': rupees(c.mrpPaise)}), style: ts(16, c: C.mute)),
      gap,
      TextField(
          controller: price,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          onChanged: (_) => setState(() {}),
          style: ts(26, w: 800, c: C.maroon),
          decoration: InputDecoration(labelText: t('Your price for each (₹)'), helperText: t('What you want to get, after tax'), helperMaxLines: 2)),
      gap,
      Text(t('How many do you have?'), textAlign: TextAlign.center, style: ts(18, c: C.maroon)),
      Center(child: Stepper2(value: count, big: true, name: t('tyres'), onChanged: (v) => setState(() => count = v))),
      if (old) ...[
        gap,
        TextField(controller: retreader, onChanged: (_) => setState(() {}), style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Who retreaded or repaired it'))),
        gap,
        TextField(controller: note, onChanged: (_) => setState(() {}), style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Who checked it, and what they found'))),
      ],
      gap,
      Btn(t('Send to Tyre It'), kind: Kind.green, icon: Icons.check, busy: busy, onTap: ready ? send : null),
    ]);
  }
}
