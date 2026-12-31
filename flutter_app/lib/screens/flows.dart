import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/i18n.dart';
import '../core/phone.dart';
import '../core/tyre_reader.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/mock_api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'bill.dart';
import 'common.dart';

// The small tasks that move an order along. Each is one sheet with one button.

/// Lets tests supply a picture without a camera.
Future<({String name, Uint8List bytes})?> Function(bool camera)? fakePick;

Future<({String name, Uint8List bytes})?> _pick(bool camera) async {
  if (fakePick != null) return fakePick!(camera);
  if (camera) {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 80);
    return x == null ? null : (name: x.name, bytes: await x.readAsBytes());
  }
  final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png']);
  return f == null ? null : (name: f.name, bytes: await f.readAsBytes());
}

/// An accepted order whose tax bill Tyre It does not have yet.
bool needsBill(PartnerOrder o) =>
    o.paid && !o.invoiceUploaded && (o.status == PartStatus.accepted || o.status == PartStatus.ready || o.status == PartStatus.inTransit || o.delivered);

/// The one thing to do next with an order, or null when there is nothing.
({String label, IconData icon, Kind kind})? nextStep(PartnerOrder o) {
  if (store.unseenFor(o.id) != null) return (label: t('See the change'), icon: Icons.priority_high, kind: Kind.red);
  if (store.returnFor(o.id) != null) return (label: t('Take back the old tyre'), icon: Icons.assignment_return, kind: Kind.red);
  final give = (label: t('Give tyres — enter code'), icon: Icons.pin, kind: Kind.green);
  // The server lets nothing leave the shop before the bill is on record.
  final bill = (label: t('Add your bill'), icon: Icons.receipt_long, kind: Kind.red);
  return switch (o.status) {
    PartStatus.awaitingConfirmation => (label: t('Answer: do you have it?'), icon: Icons.help, kind: Kind.red),
    PartStatus.placed => (label: t('See new order'), icon: Icons.notifications_active, kind: Kind.red),
    PartStatus.accepted when needsBill(o) => bill,
    PartStatus.accepted => (label: t('Packed? Take a photo'), icon: Icons.photo_camera, kind: Kind.red),
    PartStatus.ready when needsBill(o) && o.way != Way.fittedHere => bill,
    PartStatus.ready => switch (o.way) {
        Way.youDeliver => (label: t('Start delivery'), icon: Icons.delivery_dining, kind: Kind.red),
        Way.runnerCollects => (label: o.collectCodeRequired ? t('Give to runner — enter code') : t('Runner has taken them'), icon: Icons.directions_run, kind: Kind.green),
        Way.customerCollects => give,
        Way.fittedHere => null,
      },
    PartStatus.inTransit when o.way == Way.youDeliver => give,
    _ => null,
  };
}

/// Orders waiting for a yes or no are answered on the full-screen alert.
bool answeredOnAlert(PartnerOrder o) => store.unseenFor(o.id) != null || o.status == PartStatus.placed || o.status == PartStatus.awaitingConfirmation;

/// Sends an order action and says plainly whether it worked.
Future<bool> act(String action, Future<void> Function(String key) call, {String? done}) async {
  final error = await store.send(action, call);
  if (error != null) {
    toast(null, errorText(error), bad: true);
  } else if (done != null) {
    toast(null, done);
  }
  return error == null;
}

/// A call that is not an order action: stock price, tickets, offers.
Future<bool> run(Future<void> Function() call, {String? done}) async {
  try {
    await call();
  } on ApiException catch (e) {
    toast(null, errorText(e.code), bad: true);
    return false;
  }
  await store.refresh();
  if (done != null) toast(null, done);
  return true;
}

Future<void> doNext(BuildContext context, PartnerOrder o) async {
  final back = store.returnFor(o.id);
  if (back != null) return returnSheet(context, back);
  if (needsBill(o) && o.way != Way.fittedHere) return billSheet(context, o);
  switch (o.status) {
    case PartStatus.accepted:
      return needsBill(o) ? billSheet(context, o) : readySheet(context, o);
    case PartStatus.ready when o.way == Way.youDeliver:
      await act('send:${o.id}', (k) => store.api.dispatch(k, o.id), done: t('Delivery started. Drive safely.'));
    case PartStatus.ready when o.way == Way.runnerCollects && !o.collectCodeRequired:
      await act('send:${o.id}', (k) => store.api.dispatch(k, o.id), done: t('Done. The runner has the tyres.'));
    case PartStatus.ready || PartStatus.inTransit:
      return codeSheet(context, o);
    default:
  }
}

Future<void> billSheet(BuildContext context, PartnerOrder o) => sheet(context, title: t('The bill'), builder: (_) => BillChoice(o, own: _Bill(o)));

/// A photo from the camera or the gallery, shrunk to send.
Future<({String name, Uint8List bytes})?> pickPhoto(bool camera) async {
  if (fakePick != null) return fakePick!(camera);
  final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
  return x == null ? null : (name: x.name, bytes: await x.readAsBytes());
}

/// A signature or stamp: a picture only, shrunk, as JPEG where the phone can.
Future<({String name, Uint8List bytes})?> pickSignature(bool camera) async {
  if (fakePick != null) return fakePick!(camera);
  final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 1000, imageQuality: 85);
  return x == null ? null : (name: x.name, bytes: await x.readAsBytes());
}

class _Bill extends StatefulWidget {
  final PartnerOrder o;
  const _Bill(this.o);
  @override
  State<_Bill> createState() => _BillState();
}

class _BillState extends State<_Bill> {
  ({String name, Uint8List bytes})? file;

  /// Kept so a retry does not upload the same photo twice.
  String? fileId;
  final number = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }

  Future<void> pick(bool camera) async {
    try {
      final f = await _pick(camera);
      if (f != null && mounted) {
        setState(() {
          file = f;
          fileId = null;
        });
      }
    } catch (_) {
      if (mounted) toast(context, t('This phone could not open it.'), bad: true);
    }
  }

  Future<void> send() async {
    setState(() => busy = true);
    final o = widget.o, bill = number.text.trim();
    var ok = false;
    try {
      final id = fileId ??= await store.api.upload('invoice', file!.name, file!.bytes);
      ok = await act('bill:${o.id}:$id:$bill', (k) => store.api.invoice(k, o.id, fileId: id, invoiceNumber: bill, amountPaise: o.invoiceAmountPaise), done: t('Bill saved.'));
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o, f = file;
    final photo = f != null && !f.name.toLowerCase().endsWith('.pdf');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t('Make your shop bill like this, then send its photo.'), style: ts(17, c: C.mute)),
      gap,
      Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (o.billing != null) Fact(t('Bill to'), o.billing!.name),
        if (o.billing?.address != null) Fact(t('Address'), o.billing!.address!),
        if (o.billing?.gstin != null) Fact(t('Customer’s GSTIN'), o.billing!.gstin!),
        for (final l in o.lines) Fact('${l.qty} × ${l.name} ${l.size}', t('{price} each', {'price': rupees(l.unitPricePaise)})),
        const Divider(color: C.line, thickness: 2),
        Fact(t('Bill total, tax included'), rupees(o.invoiceAmountPaise)),
      ])),
      gap,
      TextField(controller: number, onChanged: (_) => setState(() {}), inputFormatters: [LengthLimitingTextInputFormatter(40)], style: ts(22, w: 700, c: C.maroon), decoration: InputDecoration(labelText: t('Bill number'))),
      gap,
      if (f == null) ...[
        Btn(t('Take a photo of the bill'), icon: Icons.photo_camera, onTap: () => pick(true)),
        gap,
        Btn(t('Choose a PDF or photo'), icon: Icons.upload_file, kind: Kind.white, onTap: () => pick(false)),
      ] else ...[
        Box(color: C.mint, child: Column(children: [
          if (photo) ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(f.bytes, height: 180, fit: BoxFit.cover, errorBuilder: (_, _, _) => const AppIcon(Icons.image, size: 80, color: C.leaf))) else const AppIcon(Icons.picture_as_pdf, size: 64, color: C.leaf),
          Text(f.name, textAlign: TextAlign.center, style: ts(16, c: C.maroon)),
        ])),
        gap,
        if (number.text.trim().isEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t('Type the bill number first.'), textAlign: TextAlign.center, style: ts(17, w: 700, c: C.redDeep))),
        Btn(t('Send this bill'), icon: Icons.check, kind: Kind.green, busy: busy, onTap: number.text.trim().isEmpty ? null : send),
        gap,
        Btn(t('Change the photo'), kind: Kind.quiet, small: true, onTap: busy ? null : () => setState(() => file = null)),
      ],
    ]);
  }
}

Future<void> readySheet(BuildContext context, PartnerOrder o) => sheet(context, title: t('Pack the tyres'), builder: (_) => _Ready(o));

class _Ready extends StatefulWidget {
  final PartnerOrder o;
  const _Ready(this.o);
  @override
  State<_Ready> createState() => _ReadyState();
}

class _ReadyState extends State<_Ready> {
  ({String name, Uint8List bytes})? photo;
  String? fileId;
  final dot = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    dot.dispose();
    super.dispose();
  }

  Future<void> take() async {
    try {
      final f = await _pick(true);
      if (f != null && mounted) {
        setState(() {
          photo = f;
          fileId = null;
        });
      }
    } catch (_) {
      if (mounted) toast(context, t('This phone could not open it.'), bad: true);
    }
  }

  Future<void> readWeek() async {
    try {
      final marks = await readTyre();
      if (marks == null || !mounted) return;
      if (marks.week == null) return toast(context, t('Could not read it. Type the 4 digits.'), bad: true);
      setState(() => dot.text = marks.week!);
    } catch (_) {
      if (mounted) toast(context, t('This phone could not open it.'), bad: true);
    }
  }

  Future<void> send() async {
    setState(() => busy = true);
    final o = widget.o;
    var ok = false;
    try {
      final id = fileId ??= await store.api.upload('proof', photo!.name, photo!.bytes);
      ok = await act('ready:${o.id}:$id:${dot.text}', (k) => store.api.ready(k, o.id, fileIds: [id], dotCodes: [if (dot.text.length == 4) dot.text]), done: t('Marked ready. Tyre It has been told.'));
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in widget.o.lines) Padding(padding: const EdgeInsets.only(bottom: 8), child: Box(child: LineRow(l))),
        Text(t('Take one photo showing all of them.'), style: ts(18, c: C.maroon)),
        gap,
        if (photo == null)
          Btn(t('Take photo'), icon: Icons.photo_camera, onTap: take)
        else
          Box(color: C.mint, child: Row(children: [
            const AppIcon(Icons.check_circle, color: C.leaf, size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(t('Photo added'), style: ts(20, w: 700, c: C.maroon))),
            TextButton(onPressed: take, child: Text(t('Again'), style: ts(17, w: 700, c: C.red))),
          ])),
        gap,
        TextField(
            controller: dot,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            style: ts(22, w: 700, c: C.maroon, tab: true),
            decoration: InputDecoration(labelText: t('Week number on the tyre (if you see it)'), helperText: t('4 digits after DOT, like 3225'), helperMaxLines: 2)),
        if (phone.android) ...[
          const SizedBox(height: 6),
          Btn(t('Read it with the camera'), icon: Icons.center_focus_strong, kind: Kind.quiet, small: true, onTap: readWeek),
        ],
        gap,
        Btn(t('Tyres are ready'), icon: Icons.check, kind: Kind.green, busy: busy, onTap: photo == null ? null : send),
      ]);
}

Future<void> codeSheet(BuildContext context, PartnerOrder o) => sheet(context, title: t('Give the tyres'), builder: (_) => _Code(o));

/// The runner or the customer says four digits; the server checks them.
class _Code extends StatefulWidget {
  final PartnerOrder o;
  const _Code(this.o);
  @override
  State<_Code> createState() => _CodeState();
}

class _CodeState extends State<_Code> {
  String code = '';
  bool busy = false;
  String? error;

  Future<void> key(String d) async {
    if (busy || code.length >= 4) return;
    setState(() {
      code += d;
      error = null;
    });
    if (code.length < 4) return;
    setState(() => busy = true);
    final o = widget.o, toRunner = o.way == Way.runnerCollects, typed = code;
    final e = await store.send('code:${o.id}:$typed', (k) => toRunner ? store.api.dispatch(k, o.id, otp: typed) : store.api.handover(k, o.id, typed));
    if (!mounted) return;
    if (e == null) {
      HapticFeedback.heavyImpact();
      toast(context, toRunner ? t('Done. The runner has the tyres.') : store.helper ? t('Done!') : t('Done! {money} will come in your payments.', {'money': rupees(o.netPayablePaise)}));
      Navigator.pop(context);
    } else {
      setState(() {
        busy = false;
        code = '';
        error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.o, api = store.api;
    final who = o.way == Way.runnerCollects ? t('Ask the runner for the 4-digit code') : t('Ask the customer for the 4-digit code');
    Widget keyBtn(String d, {IconData? icon, VoidCallback? on}) => Expanded(
        child: Padding(
            padding: const EdgeInsets.all(4),
            child: Semantics(
                container: true,
                button: true,
                label: icon == null ? d : t('Delete'),
                excludeSemantics: true,
                onTap: on ?? () => key(d),
                child: Material(color: C.white, borderRadius: BorderRadius.circular(18), child: InkWell(borderRadius: BorderRadius.circular(18), onTap: on ?? () => key(d), child: SizedBox(height: 58, child: Center(child: icon != null ? AppIcon(icon, size: 28, color: C.maroon) : Text(d, style: ts(28, w: 750, c: C.maroon)))))))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(who, textAlign: TextAlign.center, style: ts(19, w: 650, c: C.maroon)),
      gap,
      Semantics(
          label: t('{n} of 4 digits typed', {'n': code.length}),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 4; i++)
              Container(
                  width: 56,
                  height: 66,
                  margin: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: C.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: error != null ? C.red : i == code.length ? C.maroon : C.line, width: 3)),
                  child: ExcludeSemantics(child: Text(i < code.length ? code[i] : '', style: ts(34, w: 800, c: C.maroon)))),
          ])),
      SizedBox(height: 34, child: Center(child: busy ? Text(t('Checking…'), style: ts(17, c: C.mute)) : FittedBox(fit: BoxFit.scaleDown, child: Text(error ?? '', textAlign: TextAlign.center, style: ts(17, w: 700, c: C.redDeep))))),
      for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']]) Row(children: [for (final d in row) keyBtn(d)]),
      Row(children: [const Expanded(child: SizedBox()), keyBtn('0'), keyBtn('del', icon: Icons.backspace_outlined, on: () => setState(() => code = code.isEmpty ? '' : code.substring(0, code.length - 1)))]),
      if (api is MockApi) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('Sample mode code: {code}', {'code': api.codeFor(o.id)}), textAlign: TextAlign.center, style: ts(15, c: C.mute))),
    ]);
  }
}

/// Why an order or a stock question gets a no. Saying how many are left also
/// corrects the stock.
class RejectReasons extends StatefulWidget {
  final PartnerOrder o;
  const RejectReasons(this.o, {super.key});
  @override
  State<RejectReasons> createState() => _RejectState();
}

class _RejectState extends State<RejectReasons> {
  bool some = false, busy = false;
  int have = 1;

  /// How many of each line the shop has, when it can take part of an order.
  late final Map<String, int> counts = {for (final l in widget.o.lines) l.key: widget.o.lines.length == 1 ? l.qty - 1 : l.qty};

  /// A paid order can be accepted in part; a stock question can only be answered.
  bool get canSplit => widget.o.status == PartStatus.placed && widget.o.units > 1;

  Future<void> takePart() async {
    if (busy) return;
    setState(() => busy = true);
    final o = widget.o;
    final ok = await act('part:${o.id}:${counts.values.join(',')}', (k) => store.api.acceptPartial(k, o.id, counts), done: t('Accepted. Tyre It will look after the rest.'));
    if (mounted && !ok) setState(() => busy = false);
  }

  /// [reason] goes to Tyre It's operations team, so it is in English.
  /// [left] is the true free count when the no is about stock.
  Future<void> send(String reason, {int? left}) async {
    if (busy) return;
    setState(() => busy = true);
    final o = widget.o;
    // With several tyres in one order we cannot tell which one is short.
    final offer = o.lines.length == 1 ? store.bySku(o.lines.first.sku)?.offerId : null;
    final asking = o.status == PartStatus.awaitingConfirmation;
    final e = await store.send(
        'no:${o.id}:$reason', (k) => asking ? store.api.confirmStockCheck(k, o.id, false, reason: reason) : store.api.reject(k, o.id, reason));
    if (e != null) {
      toast(null, errorText(e), bad: true);
    } else {
      if (offer != null && left != null) store.countFree(offer, left);
      if (asking) await answerStockEvents(o.id);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final max = widget.o.lines.length == 1 ? widget.o.lines.first.qty - 1 : 0;
    if (some && canSplit) {
      final o = widget.o, n = counts.values.fold(0, (a, b) => a + b);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('How many do you have?'), textAlign: TextAlign.center, style: ts(21, w: 700, c: C.maroon)),
        for (final l in o.lines) ...[
          gap,
          if (o.lines.length > 1) Text('${l.name} ${l.size}', textAlign: TextAlign.center, style: ts(17, w: 700, c: C.maroon)),
          Center(child: Stepper2(value: counts[l.key]!, min: 0, max: l.qty, big: o.lines.length == 1, name: l.size, onChanged: (v) => setState(() => counts[l.key] = v))),
        ],
        gap,
        Btn(t('Accept {n} of {total}', {'n': n, 'total': o.units}), kind: Kind.green, icon: Icons.check, busy: busy, onTap: n > 0 && n < o.units ? takePart : null),
      ]);
    }
    if (some) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('How many do you have?'), textAlign: TextAlign.center, style: ts(21, w: 700, c: C.maroon)),
        gap,
        Center(child: Stepper2(value: have, min: 0, max: max, big: true, name: t('tyres'), onChanged: (v) => setState(() => have = v))),
        gap,
        Btn(t('Send'), busy: busy, onTap: () => send('Only $have in stock', left: have)),
      ]);
    }
    Widget choice(String text, IconData icon, VoidCallback on) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Btn(text, icon: icon, kind: Kind.white, onTap: busy ? null : on));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      choice(t('I do not have this tyre'), Icons.inventory_2_outlined, () => send('Out of stock', left: 0)),
      if (max >= 1 || canSplit) choice(t('I have only some'), Icons.exposure_minus_1, () => setState(() => some = true)),
      choice(t('My shop is closed'), Icons.lock_clock, () => send('Shop is closed')),
      choice(t('Cannot do it in time'), Icons.schedule, () => send('Cannot do it in time')),
      choice(t('Another reason'), Icons.more_horiz, () => send('Another reason')),
    ]);
  }
}

/// A stock question that has been answered needs no more reminding.
Future<void> answerStockEvents(String partId) async {
  for (final e in [...?store.data?.events]) {
    if (e.partId == partId && e.kind == EventKind.stockCheck && e.ackedAt == null) {
      try {
        await store.api.ackEvent(e.id);
      } on ApiException {/* it stays; nothing depends on it */}
    }
  }
  await store.refresh();
}

/// Writes to Tyre It support. [about] starts the message so they know what it is.
Future<void> ticketSheet(BuildContext context, String about, {String topic = 'other', bool profile = false, String? orderId}) =>
    sheet(context, title: t('Tell Tyre It'), builder: (_) => _TicketForm(about, topic, profile, orderId));

class _TicketForm extends StatefulWidget {
  final String about, topic;
  final bool profile;
  final String? orderId;
  const _TicketForm(this.about, this.topic, this.profile, this.orderId);
  @override
  State<_TicketForm> createState() => _TicketFormState();
}

class _TicketFormState extends State<_TicketForm> {
  final text = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> send() async {
    setState(() => busy = true);
    final message = '${widget.about}: ${text.text.trim()}';
    final ok = await run(() => widget.profile ? store.api.requestProfileChange(message) : store.api.openTicket(widget.topic, message, orderId: widget.orderId), done: t('Sent. Tyre It will call you.'));
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tag(widget.about),
        gap,
        TextField(controller: text, minLines: 3, maxLines: 5, maxLength: 1500, onChanged: (_) => setState(() {}), style: ts(18, c: C.maroon), decoration: InputDecoration(hintText: t('What is wrong?'), counterText: '')),
        gap,
        Btn(t('Send'), busy: busy, onTap: text.text.trim().isEmpty ? null : send),
      ]);
}

/// What a replacement or return asks of the dealer, in words.
String returnTitle(ChangeRequest c) => switch (c.type) {
      ChangeType.returned => t('Return'),
      ChangeType.replacement => t('Replacement'),
      ChangeType.sizeExchange => t('Size change'),
    };

/// Take the old tyre back and say how it is (spec DLR-06).
Future<void> returnSheet(BuildContext context, ChangeRequest c) => sheet(context, title: t('Take back the old tyre'), builder: (_) => _ReturnForm(c));

/// The tyre coming back, and the one to give for it.
class ReturnDetails extends StatelessWidget {
  final ChangeRequest c;
  const ReturnDetails(this.c, {super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Fact(t('Take back'), '${c.qty} × ${c.name} ${c.size}', icon: Icons.assignment_return),
          if (c.newName != null) Fact(t('Give this one instead'), '${c.qty} × ${c.newName} ${c.newSize}', icon: Icons.redo),
          if (c.reason.isNotEmpty) Fact(t('Customer says'), c.reason, icon: Icons.chat_bubble),
        ])),
        gap,
        Text(t('Do not take or give any money. Tyre It settles it.'), textAlign: TextAlign.center, style: ts(17, w: 700, c: C.redDeep)),
      ]);
}

class _ReturnForm extends StatefulWidget {
  final ChangeRequest c;
  const _ReturnForm(this.c);
  @override
  State<_ReturnForm> createState() => _ReturnFormState();
}

class _ReturnFormState extends State<_ReturnForm> {
  ReturnCondition? condition;
  ({String name, Uint8List bytes})? photo;
  String? fileId;
  bool busy = false;

  Future<void> take() async {
    try {
      final f = await _pick(true);
      if (f != null && mounted) {
        setState(() {
          photo = f;
          fileId = null;
        });
      }
    } catch (_) {
      toast(null, t('This phone could not open it.'), bad: true);
    }
  }

  Future<void> send() async {
    setState(() => busy = true);
    final c = widget.c, how = condition!;
    var ok = false;
    try {
      if (photo != null) fileId ??= await store.api.upload('proof', photo!.name, photo!.bytes);
      ok = await act('back:${c.id}:${how.wire}:$fileId', (k) => store.api.receiveReturn(k, c.id, condition: how, fileIds: [?fileId]), done: t('Saved. Keep the old tyre aside.'));
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ReturnDetails(widget.c),
        gap,
        Text(t('How is the old tyre?'), style: ts(20, w: 750, c: C.maroon)),
        for (final (value, label) in [(ReturnCondition.good, t('Good')), (ReturnCondition.damaged, t('Damaged')), (ReturnCondition.unusable, t('Cannot be used'))]) ...[
          const SizedBox(height: 6),
          Btn(label, small: true, kind: condition == value ? Kind.dark : Kind.white, icon: condition == value ? Icons.check_circle : Icons.circle_outlined, onTap: busy ? null : () => setState(() => condition = value)),
        ],
        gap,
        Btn(t('I have the old tyre'), kind: Kind.green, icon: Icons.check, busy: busy, onTap: condition == null ? null : send),
        TextButton.icon(
            onPressed: busy ? null : take,
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: C.maroon),
            icon: AppIcon(photo == null ? Icons.photo_camera : Icons.check_circle),
            label: Text(photo == null ? t('Take a photo of it (if you want)') : t('Photo added'), style: ts(17, w: 700, c: C.maroon))),
      ]);
}
