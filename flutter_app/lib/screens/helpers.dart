import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';

Future<void> helpersPage(BuildContext context) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const HelpersPage()));

/// The owner lets a worker in, or takes that back.
class HelpersPage extends StatefulWidget {
  const HelpersPage({super.key});
  @override
  State<HelpersPage> createState() => _HelpersState();
}

class _HelpersState extends State<HelpersPage> {
  List<Helper>? list;
  String? failed;
  bool busy = false;
  final name = TextEditingController(), number = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    name.dispose();
    number.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final all = await store.api.helpers();
      if (mounted) {
        setState(() {
          list = all;
          failed = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => failed = errorText(e.code));
    }
  }

  Future<void> add() async {
    if (name.text.trim().isEmpty || number.text.length != 10) return toast(context, t('Type the name and the 10-digit number.'), bad: true);
    setState(() => busy = true);
    final who = name.text.trim(), phone = '+91${number.text}';
    final refused = await store.send('helper:$who:$phone', (k) => store.api.addHelper(k, who, phone));
    if (!mounted) return;
    if (refused == null) {
      name.clear();
      number.clear();
      toast(null, t('Added. They sign in with their own number.'));
      await load();
    } else {
      toast(null, refused == ApiCode.conflict ? t('This number is already in use.') : errorText(refused), bad: true);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> remove(Helper h) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                backgroundColor: C.butter,
                title: Text(t('Remove {name}?', {'name': h.name ?? h.phone}), style: ts(22, w: 750, c: C.maroon)),
                content: Text(t('Their phone is signed out.'), style: ts(17, c: C.maroon)),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('No'), style: ts(19, w: 700, c: C.maroon))),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Yes, remove'), style: ts(19, w: 700, c: C.red))),
                ]));
    if (yes != true) return;
    try {
      await store.api.removeHelper(h.id);
      await load();
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: C.butter,
      appBar: pageBar(context, t('My helpers')),
      body: list == null
          ? Center(
              child: failed == null
                  ? const CircularProgressIndicator(color: C.red)
                  : Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(failed!, textAlign: TextAlign.center, style: ts(19, c: C.maroon)), gap, Btn(t('Try again'), onTap: load)])))
          : Screen(children: [
              Text(t('A helper can take orders and count stock. A helper never sees money, prices or bank details.'), style: ts(17, c: C.mute)),
              gap,
              for (final h in list!.where((h) => !h.owner)) ...[
                Box(
                    child: Row(children: [
                  const Icon(Icons.person, color: C.maroon, size: 32),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(h.name ?? h.phone, style: ts(20, w: 750, c: C.maroon)), Text(h.phone, style: ts(16, c: C.mute, tab: true))])),
                  TextButton(onPressed: () => remove(h), child: Text(t('Remove'), style: ts(17, w: 800, c: C.red))),
                ])),
                gap,
              ],
              Box(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('Add a helper'), style: ts(20, w: 750, c: C.maroon)),
                const SizedBox(height: 10),
                TextField(controller: name, textCapitalization: TextCapitalization.words, inputFormatters: [LengthLimitingTextInputFormatter(60)], style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Name'))),
                const SizedBox(height: 10),
                TextField(
                    controller: number,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                    style: ts(19, c: C.maroon, tab: true),
                    decoration: InputDecoration(labelText: t('Mobile number'), prefixText: '+91 ')),
                const SizedBox(height: 10),
                Btn(t('Add'), icon: Icons.person_add, busy: busy, onTap: add),
              ])),
            ]));
}
