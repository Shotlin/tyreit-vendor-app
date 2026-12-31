import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';
import 'flows.dart';

/// Set by tests, which have no share sheet.
Future<void> Function(String name, Uint8List bytes)? fakeShare;

/// The share sheet on a phone, a download on a computer: to look, send or print.
Future<void> sharePdf(BuildContext context, String name, Uint8List bytes) async {
  try {
    if (fakeShare != null) return await fakeShare!(name, bytes);
    await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: 'application/pdf')], fileNameOverrides: [name], downloadFallbackEnabled: true));
  } catch (_) {
    if (context.mounted) toast(context, t('This phone could not open it.'), bad: true);
  }
}

String _fileName(String? number) => 'bill-${(number ?? 'draft').replaceAll('/', '-')}.pdf';

/// Fetches and shares the bill the app made for [partId].
Future<void> shareBill(BuildContext context, String partId) async {
  try {
    final bill = await store.api.orderBill(partId);
    if (bill.url == null) return toast(null, t('You sent your own bill for this order.'));
    final bytes = await store.api.billPdf(bill.url!);
    if (context.mounted) await sharePdf(context, _fileName(bill.number), bytes);
  } on ApiException catch (e) {
    toast(null, errorText(e.code), bad: true);
  }
}

/// On a finished bill: share it again. Shows nothing when the shop sent its own.
class BillShare extends StatefulWidget {
  final String partId;
  const BillShare(this.partId, {super.key});
  @override
  State<BillShare> createState() => _BillShareState();
}

class _BillShareState extends State<BillShare> {
  late final Future<bool> made = store.api.orderBill(widget.partId).then((b) => b.url != null).catchError((Object _) => false);

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: made,
      builder: (context, s) => s.data != true
          ? const SizedBox.shrink()
          : Padding(padding: const EdgeInsets.only(top: 10), child: Btn(t('Share the bill'), icon: Icons.share, kind: Kind.white, small: true, onTap: () => shareBill(context, widget.partId))));
}

/// Offers to make the bill when the shop has set that up; otherwise [own], the
/// shop's own bill, with the way to set it up.
class BillChoice extends StatefulWidget {
  final PartnerOrder o;
  final Widget own;
  const BillChoice(this.o, {super.key, required this.own});
  @override
  State<BillChoice> createState() => _BillChoiceState();
}

class _BillChoiceState extends State<BillChoice> {
  OrderBill? bill;
  bool loading = true, useOwn = false, busy = false, looking = false;
  final name = TextEditingController(), address = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    name.dispose();
    address.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final b = await store.api.orderBill(widget.o.id);
      if (!mounted) return;
      bill = b;
      name.text = b.buyerName;
      address.text = b.buyerAddress ?? '';
    } on ApiException {
      // Without an answer the shop can still send its own bill.
    }
    if (mounted) setState(() => loading = false);
  }

  /// The two things only the dealer can put right here.
  bool get typing => bill!.blockers.containsKey('buyer_address_needed') || bill!.blockers.containsKey('name_not_printable');

  bool get canMake => bill != null && (bill!.issued || bill!.canIssue || (typing && bill!.blockers.keys.every((c) => c == 'buyer_address_needed' || c == 'name_not_printable')));

  Future<void> look() async {
    setState(() => looking = true);
    try {
      final bytes = await store.api.draftBill(widget.o.id);
      if (mounted) await sharePdf(context, _fileName(null), bytes);
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
    if (mounted) setState(() => looking = false);
  }

  Future<void> make() async {
    final n = typing ? name.text.trim() : null, a = typing ? address.text.trim() : null;
    bool english(String s) => s.runes.every((r) => r < 128);
    if (typing && (n!.length < 2 || a!.length < 5 || !english(n) || !english(a))) {
      return toast(context, t('Type the name and address in English letters.'), bad: true);
    }
    setState(() => busy = true);
    final ok = await act('makebill:${widget.o.id}:$n:$a', (k) => store.api.issueBill(k, widget.o.id, buyerName: n, buyerAddress: a), done: t('Bill made.'));
    if (ok) await load();
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: C.red)));
    final b = bill;
    if (b != null && b.issued) return _made(b);
    if (!useOwn && canMake) return _preview(b!);
    final blocked = b?.blockers ?? const <String, String>{};
    if (store.helper) return Text(t('Ask the owner to add the bill for this order.'), style: ts(19, w: 700, c: C.maroon));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (blocked.containsKey('composition_scheme')) ...[Text(t('Shops in the composition scheme send their own bill.'), style: ts(17, w: 700, c: C.redDeep)), gap],
      if (blocked.containsKey('e_invoice_needed')) ...[Text(t('This customer needs an e-invoice. Make it in your billing software and send it here.'), style: ts(17, w: 700, c: C.redDeep)), gap],
      widget.own,
      if (blocked.containsKey('setup_needed')) ...[
        gap,
        Btn(t('Let the app make your bills'), icon: Icons.auto_awesome, kind: Kind.quiet, small: true, onTap: () async {
          await billSetupPage(context);
          if (mounted) {
            setState(() => loading = true);
            await load();
          }
        }),
      ],
    ]);
  }

  Widget _preview(OrderBill b) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!typing) Fact(t('Bill to'), [b.buyerName, b.buyerAddress].nonNulls.join('\n')),
          if (b.buyerGstin != null) Fact(t('Customer’s GSTIN'), b.buyerGstin!),
          for (final l in b.lines) Fact('${l.qty} × ${l.name}', store.helper ? '' : rupees(l.totalPaise)),
          if (!store.helper) ...[
            const Divider(color: C.line, thickness: 2),
            Fact(t('Bill total, tax included'), rupees(b.totalPaise)),
            Text(t('GST inside it: {amount}', {'amount': rupees(b.gstPaise)}), style: ts(15, c: C.mute)),
          ],
        ])),
        gap,
        if (typing) ...[
          Text(t('The bill prints in English. Type the customer’s name and address in English letters.'), style: ts(17, w: 700, c: C.maroon)),
          gap,
          TextField(controller: name, style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Customer’s name'))),
          gap,
          TextField(controller: address, minLines: 2, maxLines: 3, style: ts(19, c: C.maroon), decoration: InputDecoration(labelText: t('Address'))),
          gap,
        ],
        Btn(t('Make the bill'), icon: Icons.check, kind: Kind.green, busy: busy, onTap: make),
        const SizedBox(height: 6),
        Text(t('A bill cannot be changed after it is made.'), textAlign: TextAlign.center, style: ts(15, c: C.mute)),
        if (!store.helper) ...[
          gap,
          Btn(t('See the PDF first'), icon: Icons.visibility, kind: Kind.white, small: true, busy: looking, onTap: look),
          gap,
          Btn(t('Send my own bill instead'), kind: Kind.quiet, small: true, onTap: busy ? null : () => setState(() => useOwn = true)),
        ],
      ]);

  Widget _made(OrderBill b) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Box(
            color: C.mint,
            child: Column(children: [
              const AppIcon(Icons.check_circle, size: 56, color: C.leaf),
              Text(t('Bill made and sent to Tyre It'), textAlign: TextAlign.center, style: ts(20, w: 800, c: C.maroon)),
              Text(b.number ?? '', style: ts(17, c: C.mute, tab: true)),
            ])),
        if (!store.helper) ...[gap, Btn(t('Share the bill'), icon: Icons.share, onTap: () => shareBill(context, widget.o.id))],
        gap,
        Btn(t('Done'), kind: Kind.quiet, small: true, onTap: () => Navigator.pop(context)),
      ]);
}

Future<void> billSetupPage(BuildContext context) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const BillSetupPage()));

/// Once: what every bill of this shop carries.
class BillSetupPage extends StatefulWidget {
  const BillSetupPage({super.key});
  @override
  State<BillSetupPage> createState() => _BillSetupState();
}

class _BillSetupState extends State<BillSetupPage> {
  BillSetup? setup;
  String? failed, signature;
  bool busy = false, composition = false, eInvoice = false;
  final gstin = TextEditingController(), trade = TextEditingController(), address = TextEditingController(), prefix = TextEditingController(), start = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in [gstin, trade, address, prefix, start]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    try {
      final s = await store.api.billSetup();
      if (!mounted) return;
      setState(() {
        setup = s;
        failed = null;
        gstin.text = s.gstin ?? '';
        trade.text = s.tradeName ?? '';
        address.text = s.address;
        prefix.text = s.prefix ?? '';
        signature = s.signatureFileId;
        composition = s.compositionScheme;
        eInvoice = s.eInvoiceApplies;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => failed = errorText(e.code));
    }
  }

  Future<void> photo(bool camera) async {
    try {
      final file = await pickSignature(camera);
      if (file == null || !mounted) return;
      // The server prints JPEG pictures only.
      if (file.bytes.length < 3 || file.bytes[0] != 0xFF || file.bytes[1] != 0xD8) return toast(context, t('Choose a JPG photo.'), bad: true);
      setState(() => busy = true);
      final id = await store.api.upload('invoice', 'signature.jpg', file.bytes);
      if (mounted) setState(() => signature = id);
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    } catch (_) {
      if (mounted) toast(context, t('This phone could not open it.'), bad: true);
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> save() async {
    final g = gstin.text.trim().toUpperCase(), p = prefix.text.trim().toUpperCase();
    if (!validGstin(g)) return toast(context, t('Check the GSTIN. It has 15 letters and numbers.'), bad: true);
    if (p.isEmpty) return toast(context, t('Type 1 to 4 letters for your bill numbers.'), bad: true);
    if (address.text.trim().length < 5) return toast(context, t('Type your shop address.'), bad: true);
    if (signature == null && setup?.stampFileId == null) return toast(context, t('Add a photo of your signature or stamp.'), bad: true);
    setState(() => busy = true);
    try {
      await store.api.saveBillSetup({
        'gstin': g,
        'prefix': p,
        'address': address.text.trim(),
        'tradeName': trade.text.trim(),
        if (int.tryParse(start.text) != null) 'startNumber': int.parse(start.text),
        'signatureFileId': ?signature,
        'eInvoiceApplies': eInvoice,
        'compositionScheme': composition,
      });
      if (!mounted) return;
      toast(context, t('Saved. The app can make your bills now.'));
      Navigator.pop(context);
      return;
    } on ApiException catch (e) {
      toast(null, e.code == ApiCode.validation || e.code == ApiCode.conflict ? t('Tyre It did not accept these details. Check the GSTIN and letters.') : errorText(e.code), bad: true);
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _field(TextEditingController c, String label, {int lines = 1, int? max, TextInputType? keys, List<TextInputFormatter> only = const []}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
          controller: c,
          minLines: lines,
          maxLines: lines,
          keyboardType: keys,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [...only, if (max != null) LengthLimitingTextInputFormatter(max)],
          style: ts(19, w: 700, c: C.maroon),
          decoration: InputDecoration(labelText: label)));

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: C.butter,
      appBar: pageBar(context, t('Your GST bill')),
      body: setup == null
          ? Center(
              child: failed == null
                  ? const CircularProgressIndicator(color: C.red)
                  : Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(failed!, textAlign: TextAlign.center, style: ts(19, c: C.maroon)), gap, Btn(t('Try again'), onTap: load)])))
          : Screen(bottom: Btn(t('Save'), icon: Icons.check, kind: Kind.green, busy: busy, onTap: save), children: [
              Text(t('Set this up once. Then the app makes the bill for each order.'), style: ts(17, c: C.mute)),
              gap,
              Box(child: Fact(t('Shop'), setup!.legalName)),
              gap,
              _field(gstin, t('Your GSTIN'), max: 15),
              _field(trade, t('Shop name on the bill (if different)'), max: 120),
              _field(address, t('Address'), lines: 2, max: 300),
              _field(prefix, t('Letters for your bill numbers, like GT'), max: 4, only: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]'))]),
              if (setup!.prefix == null)
                _field(start, t('First bill number (empty means 1)'), max: 5, keys: TextInputType.number, only: [FilteringTextInputFormatter.digitsOnly])
              else
                Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(t('Next bill: {number}', {'number': setup!.nextNumber ?? ''}), style: ts(16, c: C.mute))),
              Box(
                  color: signature == null ? C.white : C.mint,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(signature == null ? t('Your signature or stamp') : t('Signature or stamp added'), style: ts(19, w: 750, c: C.maroon)),
                    const SizedBox(height: 8),
                    Btn(t('Take a photo'), icon: Icons.photo_camera, small: true, kind: Kind.dark, onTap: busy ? null : () => photo(true)),
                    const SizedBox(height: 8),
                    Btn(t('Choose from gallery'), icon: Icons.photo, small: true, kind: Kind.white, onTap: busy ? null : () => photo(false)),
                  ])),
              gap,
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: C.leaf,
                  value: composition,
                  title: Text(t('My shop is in the composition scheme'), style: ts(17, w: 700, c: C.maroon)),
                  onChanged: (v) => setState(() => composition = v)),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: C.leaf,
                  value: eInvoice,
                  title: Text(t('E-invoicing applies to my business'), style: ts(17, w: 700, c: C.maroon)),
                  onChanged: (v) => setState(() => eInvoice = v)),
              Box(color: C.blush, child: Text(t('Show your first bill to your accountant (CA). The tax rates have not been checked by one.'), style: ts(16, c: C.maroon))),
            ]));
}
