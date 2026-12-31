import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';

Future<void> whatsappPage(BuildContext context) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const WhatsAppPage()));

/// A WhatsApp message for each new order, and again if nobody answers.
class WhatsAppPage extends StatefulWidget {
  const WhatsAppPage({super.key});
  @override
  State<WhatsAppPage> createState() => _WhatsAppState();
}

class _WhatsAppState extends State<WhatsAppPage> {
  AlertSettings? now;
  String? failed;
  bool busy = false;
  final number = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final a = await store.api.alertSettings();
      if (!mounted) return;
      setState(() {
        now = a;
        failed = null;
        number.text = (a.number ?? '').replaceFirst('+91', '');
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => failed = errorText(e.code));
    }
  }

  Future<bool> save(bool on) async {
    if (on && number.text.length != 10) {
      toast(context, t('Type the 10-digit WhatsApp number.'), bad: true);
      return false;
    }
    setState(() => busy = true);
    var ok = false;
    try {
      final a = await store.api.saveAlerts(on, number.text.length == 10 ? '+91${number.text}' : null);
      ok = true;
      if (mounted) setState(() => now = a);
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
    if (mounted) setState(() => busy = false);
    return ok;
  }

  Future<void> test() async {
    if (!await save(true)) return;
    try {
      final sent = await store.api.testAlert();
      final pretend = now?.delivery != 'live';
      toast(null, !sent ? t('The message could not be sent.') : pretend ? t('Test mode: the message was only pretended.') : t('Sent. Look at WhatsApp.'), bad: !sent);
    } on ApiException catch (e) {
      toast(null, errorText(e.code), bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = now;
    return Scaffold(
        backgroundColor: C.butter,
        appBar: pageBar(context, t('WhatsApp alerts')),
        body: a == null
            ? Center(
                child: failed == null
                    ? const CircularProgressIndicator(color: C.red)
                    : Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(failed!, textAlign: TextAlign.center, style: ts(19, c: C.maroon)), gap, Btn(t('Try again'), onTap: load)])))
            : Screen(children: [
                Text(t('Get a WhatsApp message for each new order, and again if nobody answers in time.'), style: ts(17, c: C.mute)),
                gap,
                if (a.delivery != 'live') ...[
                  Box(color: C.marigold, child: Text(a.delivery == 'off' ? t('WhatsApp is not set up yet. No message is sent.') : t('Test mode: no real WhatsApp message is sent yet.'), style: ts(17, w: 750, c: C.maroon))),
                  gap,
                ],
                TextField(
                    controller: number,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                    style: ts(22, w: 700, c: C.maroon, tab: true),
                    decoration: InputDecoration(labelText: t('WhatsApp number'), prefixText: '+91 ')),
                gap,
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: C.leaf,
                    value: a.whatsapp,
                    title: Text(t('Send me WhatsApp alerts'), style: ts(19, w: 700, c: C.maroon)),
                    onChanged: busy ? null : (v) => save(v)),
                gap,
                Btn(t('Send a test message'), icon: Icons.send, kind: Kind.white, busy: busy, onTap: test),
              ]));
  }
}
