import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

Future<void> claimsPage(BuildContext context) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const ClaimsPage()));

String damageWords(String code) => switch (code) {
      'manufacturing_defect' => t('Factory fault'),
      'bulge' => t('Bulge'),
      'sidewall_cut' => t('Cut in the side'),
      'crack' => t('Cracks'),
      'tread_separation' => t('Tread coming off'),
      'uneven_wear' => t('Uneven wear'),
      'bead_damage' => t('Damaged rim edge'),
      _ => t('Something else'),
    };

({String text, Color bg}) claimState(String status) => switch (status) {
      'submitted' => (text: t('Sent to Tyre It'), bg: C.marigold),
      'reviewing' => (text: t('Being checked'), bg: C.marigold),
      'sent_to_maker' => (text: t('With the tyre company'), bg: C.marigold),
      'approved' => (text: t('Approved'), bg: C.mint),
      'rejected' => (text: t('Not approved'), bg: C.blush),
      _ => (text: t('Closed'), bg: C.blush),
    };

/// Claims sent so far, and the way to send one.
class ClaimsPage extends StatefulWidget {
  const ClaimsPage({super.key});
  @override
  State<ClaimsPage> createState() => _ClaimsState();
}

class _ClaimsState extends State<ClaimsPage> {
  List<Claim>? list;
  String? failed;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final all = await store.api.claims();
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

  Future<void> start() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NewClaim()));
    if (mounted) await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: C.butter,
      appBar: pageBar(context, t('Warranty claims')),
      body: list == null
          ? Center(
              child: failed == null
                  ? const CircularProgressIndicator(color: C.red)
                  : Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(failed!, textAlign: TextAlign.center, style: ts(19, c: C.maroon)), gap, Btn(t('Try again'), onTap: load)])))
          : Screen(bottom: Btn(t('New claim'), icon: Icons.add_a_photo, onTap: start), children: [
              if (list!.isEmpty) Box(child: Text(t('A customer’s tyre failed? Send photos here. Tyre It takes it up with the company.'), textAlign: TextAlign.center, style: ts(18, c: C.maroon))),
              for (final c in list!) ...[
                Box(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Tag(claimState(c.status).text, bg: claimState(c.status).bg), const Spacer(), Text('${c.number} · ${day(c.at, store.now())}', style: ts(15, c: C.mute, tab: true))]),
                  const SizedBox(height: 6),
                  Text(c.tyreName, style: ts(19, w: 750, c: C.maroon)),
                  Text([damageWords(c.damage), ?c.customerName].join(' · '), style: ts(16, c: C.mute)),
                  if (c.officeNote != null) Fact(t('Tyre It says'), c.officeNote!),
                ])),
                gap,
              ],
            ]));
}

class NewClaim extends StatefulWidget {
  const NewClaim({super.key});
  @override
  State<NewClaim> createState() => _NewClaimState();
}

class _NewClaimState extends State<NewClaim> {
  final photos = <({String name, Uint8List bytes})>[];
  final uploaded = <int, String>{};
  String? damage;
  String tyre = '';
  bool busy = false;
  final week = TextEditingController(), customer = TextEditingController(), note = TextEditingController();

  @override
  void dispose() {
    week.dispose();
    customer.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> photo(bool camera) async {
    try {
      final p = await pickPhoto(camera);
      if (p != null && mounted) setState(() => photos.add(p));
    } catch (_) {
      if (mounted) toast(context, t('This phone could not open it.'), bad: true);
    }
  }

  Future<void> readWeek() async {
    try {
      final marks = await readTyre();
      if (marks == null || !mounted) return;
      if (marks.week == null) return toast(context, t('Could not read it. Type the 4 digits.'), bad: true);
      setState(() => week.text = marks.week!);
    } catch (_) {
      if (mounted) toast(context, t('This phone could not open it.'), bad: true);
    }
  }

  /// What is still missing, or null when it can go.
  String? get missing => photos.isEmpty
      ? t('Add a photo of the damage.')
      : tyre.trim().length < 2
          ? t('Say which tyre it is.')
          : damage == null
              ? t('Tap what is wrong with it.')
              : week.text.isNotEmpty && !RegExp(r'^(0[1-9]|[1-4]\d|5[0-3])\d\d$').hasMatch(week.text)
                  ? t('The week number is 4 digits, like 3225.')
                  : null;

  Future<void> send() async {
    final m = missing;
    if (m != null) return toast(context, m, bad: true);
    setState(() => busy = true);
    try {
      for (var i = 0; i < photos.length; i++) {
        uploaded[i] ??= await store.api.upload('claim', photos[i].name, photos[i].bytes);
      }
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
      if (mounted) setState(() => busy = false);
      return;
    }
    final claim = <String, Object?>{
      'tyreName': tyre.trim(),
      'damage': damage,
      'fileIds': [for (var i = 0; i < photos.length; i++) uploaded[i]],
      if (week.text.isNotEmpty) 'weekCode': week.text,
      if (customer.text.trim().isNotEmpty) 'customerName': customer.text.trim(),
      if (note.text.trim().isNotEmpty) 'notes': note.text.trim(),
    };
    final ok = await act('claim:${uploaded.values.join(',')}:$damage', (k) => store.api.addClaim(k, claim), done: t('Claim sent. You will see what happens here.'));
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: C.butter,
      appBar: pageBar(context, t('New claim')),
      body: Screen(bottom: Btn(t('Send claim'), icon: Icons.send, kind: Kind.green, busy: busy, onTap: send), children: [
        Text(t('Photos of the damage and the side of the tyre'), style: ts(19, w: 750, c: C.maroon)),
        const SizedBox(height: 8),
        if (photos.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final p in photos)
                  ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(p.bytes, width: 92, height: 92, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(width: 92, height: 92, color: C.mint, child: const Icon(Icons.image, color: C.leaf, size: 40)))),
              ])),
        if (photos.length < 6) ...[
          Btn(t('Take a photo'), icon: Icons.photo_camera, kind: Kind.dark, small: true, onTap: busy ? null : () => photo(true)),
          const SizedBox(height: 8),
          Btn(t('Choose from gallery'), icon: Icons.photo, kind: Kind.white, small: true, onTap: busy ? null : () => photo(false)),
        ],
        gap,
        Autocomplete<String>(
            optionsBuilder: (v) {
              final q = v.text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
              if (q.length < 2) return const Iterable<String>.empty();
              return {for (final s in store.stock) '${s.brandName} ${s.name} ${s.size}'}.where((n) => n.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '').contains(q)).take(5);
            },
            onSelected: (v) => tyre = v,
            fieldViewBuilder: (context, c, focus, submit) =>
                TextField(controller: c, focusNode: focus, onChanged: (v) => tyre = v, style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Which tyre (name and size)')))),
        gap,
        Text(t('What is wrong?'), style: ts(19, w: 750, c: C.maroon)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final d in claimDamage)
            ChoiceChip(
                label: Text(damageWords(d), style: ts(17, w: 700, c: damage == d ? C.butter : C.maroon)),
                selected: damage == d,
                showCheckmark: false,
                selectedColor: C.maroon,
                backgroundColor: C.white,
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                onSelected: (_) => setState(() => damage = d)),
        ]),
        gap,
        TextField(
            controller: week,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            style: ts(22, w: 700, c: C.maroon, tab: true),
            decoration: InputDecoration(labelText: t('Week number on the tyre (if you see it)'), helperText: t('4 digits after DOT, like 3225'), helperMaxLines: 2)),
        if (phone.android) ...[
          const SizedBox(height: 6),
          Btn(t('Read it with the camera'), icon: Icons.center_focus_strong, kind: Kind.quiet, small: true, onTap: readWeek),
        ],
        gap,
        TextField(controller: customer, textCapitalization: TextCapitalization.words, inputFormatters: [LengthLimitingTextInputFormatter(80)], style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Customer’s name (if you have it)'))),
        gap,
        TextField(controller: note, minLines: 2, maxLines: 4, inputFormatters: [LengthLimitingTextInputFormatter(1000)], style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Anything else (if you like)'))),
      ]));
}
