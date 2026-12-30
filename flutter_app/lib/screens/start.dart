import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/mock_api.dart';
import '../data/sample.dart';
import '../ui/kit.dart';
import '../ui/logo.dart';
import '../ui/theme.dart';
import 'common.dart';

class _Frame extends StatelessWidget {
  final List<Widget> children;
  const _Frame(this.children);
  @override
  Widget build(BuildContext context) => Scaffold(
      body: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Center(child: Logo(h: 66)),
                    Center(child: Text('PARTNER', style: ts(20, w: 800, c: C.red, h: 1.6).copyWith(letterSpacing: 8))),
                    const SizedBox(height: 16),
                    ...children,
                  ]))))));
}

/// The first screen ever: two big buttons, both languages readable.
class Language extends StatelessWidget {
  const Language({super.key});
  @override
  Widget build(BuildContext context) => _Frame([
        ExcludeSemantics(child: Image.asset('assets/img/fitter-thumb.webp', height: 190, errorBuilder: (_, _, _) => const SizedBox())),
        const SizedBox(height: 16),
        Text('Choose your language\nअपनी भाषा चुनें', textAlign: TextAlign.center, style: ts(22, w: 700, c: C.maroon)),
        const SizedBox(height: 16),
        Btn('हिंदी', onTap: () => store.setLanguage('hi')),
        gap,
        Btn('English', kind: Kind.dark, onTap: () => store.setLanguage('en')),
      ]);
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final phone = TextEditingController(), code = TextEditingController();

  /// Set once the code has been sent.
  CodeRequest? sent;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    phone.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await f();
    } on ApiException catch (e) {
      error = e.code == ApiCode.offline ? t('No internet. Nothing was sent. Try again.') : errorText(e.code);
    }
    if (mounted) setState(() => busy = false);
  }

  String get number => '+91${phone.text}';

  void send() => run(() async {
        sent = await store.api.requestCode(number);
        code.clear();
      });

  void verify() => run(() => store.signIn(sent!.requestId, code.text));

  Widget field(TextEditingController c, int length, String label, VoidCallback done, {String? prefix}) => TextField(
      key: ValueKey(label),
      controller: c,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
      onChanged: (v) => setState(() => error = null),
      onSubmitted: (v) => v.length == length ? done() : null,
      // A number with "+91" in front reads from the left.
      textAlign: prefix == null ? TextAlign.center : TextAlign.start,
      style: ts(30, w: 800, c: C.maroon, tab: true),
      decoration: InputDecoration(labelText: label, prefixText: prefix));

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _body(context));

  Widget _body(BuildContext context) {
    final request = sent;
    final sample = store.api is MockApi;
    final help = sample ? demoCode : request?.devCode;
    return _Frame([
      Text(request != null ? t('Type the code we sent to {phone}', {'phone': phone.text}) : t('Sign in with your shop’s mobile number'), textAlign: TextAlign.center, style: ts(20, w: 650, c: C.maroon)),
      const SizedBox(height: 14),
      request != null ? field(code, 6, t('6-digit code'), verify) : field(phone, 10, t('Mobile number'), send, prefix: '+91 '),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, textAlign: TextAlign.center, style: ts(17, w: 700, c: C.redDeep))),
      const SizedBox(height: 14),
      request != null ? Btn(t('Sign in'), busy: busy, onTap: code.text.length == 6 ? verify : null) : Btn(t('Send code'), busy: busy, onTap: phone.text.length == 10 ? send : null),
      if (request != null)
        TextButton(
            onPressed: () => setState(() {
                  sent = null;
                  code.clear();
                  error = null;
                }),
            child: Text(t('Change number'), style: ts(18, w: 700, c: C.maroon))),
      gap,
      Btn(t('Call Tyre It'), icon: Icons.call, kind: Kind.quiet, small: true, onTap: () => callSupport(context)),
      // Sample mode, or a development server that shows the code instead of texting it.
      if (help != null) ...[
        const SizedBox(height: 18),
        Box(color: const Color(0xFFEDE6DA), child: Column(children: [
          Text(sample ? t('Sample mode: number {phone}, code {code}', {'phone': demoPhone.substring(3), 'code': demoCode}) : t('Test server code: {code}', {'code': help}), textAlign: TextAlign.center, style: ts(16, c: C.maroon)),
          const SizedBox(height: 8),
          Btn(sample ? t('Use the sample number') : t('Fill it in'), kind: Kind.white, small: true, onTap: () => setState(() => request != null ? code.text = help : phone.text = demoPhone.substring(3))),
        ])),
      ],
      TextButton(onPressed: () => store.setLanguage(isHindi ? 'en' : 'hi'), child: Text(isHindi ? 'English' : 'हिंदी', style: ts(18, w: 700, c: C.red))),
    ]);
  }
}
