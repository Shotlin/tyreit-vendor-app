import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';

/// Bookings to show on Today: due today or left over from before.
List<Job> jobsNow() => [for (final j in store.data?.jobs ?? const <Job>[]) if (j.atVehicle && j.date.compareTo(dateKey(store.now())) <= 0) j]..sort((a, b) => '${a.date}${a.slot}'.compareTo('${b.date}${b.slot}'));

/// Bookings on later days.
List<Job> jobsLater() => [for (final j in store.data?.jobs ?? const <Job>[]) if (j.open && j.date.compareTo(dateKey(store.now())) > 0) j]..sort((a, b) => '${a.date}${a.slot}'.compareTo('${b.date}${b.slot}'));

String slotText(Job j) {
  final at = DateTime.tryParse('${j.date} ${j.slot}');
  if (at == null) return j.slot;
  return sameDate(at, store.now()) ? clock(at) : '${day(at, store.now())}, ${clock(at)}';
}

Future<bool> _move(Job j, {JobStatus? status, bool? fitmentVerified, String? refused, required String done}) async {
  final e = await store.send('job:${j.id}:${status?.wire}:$fitmentVerified:$refused', (_) => store.api.updateJob(j.id, status: status, fitmentVerified: fitmentVerified, refusedFitmentReason: refused));
  toast(null, e == null ? done : errorText(e), bad: e != null);
  return e == null;
}

/// One vehicle at the shop, with the one next step.
class FittingCard extends StatelessWidget {
  final Job j;
  const FittingCard(this.j, {super.key});

  @override
  Widget build(BuildContext context) {
    final waiting = switch (j.next) { JobNext.waitForTyres => t('Waiting for the tyres to reach you'), JobNext.waitForApproval => t('Waiting for the customer to say yes to extra work'), _ => null };
    return Box(
        edge: C.maroon,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Tag(t('Fitting'), bg: C.maroon, fg: C.butter, icon: Icons.build),
            const Spacer(),
            Text(slotText(j), style: ts(19, w: 800, c: C.maroon)),
          ]),
          const SizedBox(height: 8),
          if (j.vehicle != null) Text(j.vehicle!, style: ts(20, w: 800, c: C.maroon)),
          Row(children: [
            Expanded(child: Text(j.customerName ?? '', style: ts(17, c: C.mute))),
            if (j.customerPhone != null)
              IconButton(tooltip: t('Call the customer'), iconSize: 30, color: C.leaf, icon: const AppIcon(Icons.call), onPressed: () => openUrl(context, 'tel:${j.customerPhone}')),
          ]),
          for (final x in j.tyres)
            Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  AppIcon(x.here ? Icons.check_circle : Icons.schedule, size: 22, color: x.here ? C.leaf : C.mute),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${x.qty} × ${x.name} ${x.size}', style: ts(17, w: 700, c: C.maroon))),
                ])),
          if (j.work.isNotEmpty) Text(t('Also: {work}', {'work': j.work.join(', ')}), style: ts(16, c: C.mute)),
          const SizedBox(height: 10),
          if (waiting != null)
            Text(waiting, textAlign: TextAlign.center, style: ts(17, w: 700, c: C.redDeep))
          else
            _step(context),
        ]));
  }

  Widget _step(BuildContext context) => switch (j.next) {
        JobNext.checkIn => Btn(t('Vehicle has arrived'), icon: Icons.directions_car, kind: Kind.dark, onTap: () => _move(j, status: JobStatus.checkedIn, done: t('Noted.'))),
        JobNext.start => Btn(t('Start work'), icon: Icons.play_arrow, kind: Kind.dark, onTap: () => _move(j, status: JobStatus.inProgress, done: t('Noted.'))),
        JobNext.checkFitment => Btn(t('Check the fit'), icon: Icons.fact_check, kind: Kind.dark, onTap: () => fitmentSheet(context, j)),
        _ => Btn(j.needsCustomerCode ? t('Work done — enter code') : t('Work done'), icon: Icons.check, kind: Kind.green, onTap: () {
            j.needsCustomerCode ? finishSheet(context, j) : _move(j, status: JobStatus.completed, done: t('Job done.'));
          }),
      };
}

Future<void> fitmentSheet(BuildContext context, Job j) => sheet(context, title: t('Check the fit'), builder: (c) {
      Widget line(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const AppIcon(Icons.check_circle_outline, color: C.leaf), const SizedBox(width: 10), Expanded(child: Text(text, style: ts(19, w: 650, c: C.maroon)))]));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        line(t('Right size on every wheel')),
        line(t('Wheel nuts tight')),
        line(t('Air pressure set')),
        gap,
        Btn(t('All checked'), icon: Icons.check, kind: Kind.green, onTap: () {
          Navigator.pop(c);
          _move(j, fitmentVerified: true, done: t('Noted.'));
        }),
        gap,
        Btn(t('The tyre does not fit'), kind: Kind.quiet, small: true, onTap: () {
          Navigator.pop(c);
          _noFit(context, j);
        }),
      ]);
    });

Future<void> _noFit(BuildContext context, Job j) => sheet(context, title: t('Why does it not fit?'), builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (reason, label) in [('Wrong size for this vehicle', t('Wrong size for this vehicle')), ('Tyre is damaged', t('Tyre is damaged')), ('Wheel is damaged', t('Wheel is damaged'))]) ...[
        Btn(label, kind: Kind.white, onTap: () {
          Navigator.pop(c);
          _move(j, refused: reason, done: t('Sent. Tyre It will call you. Do not fit it.'));
        }),
        gap,
      ],
    ]));

Future<void> finishSheet(BuildContext context, Job j) => sheet(context, title: t('Work done'), builder: (_) => _Finish(j));

/// The customer says four digits; the server checks them.
class _Finish extends StatefulWidget {
  final Job j;
  const _Finish(this.j);
  @override
  State<_Finish> createState() => _FinishState();
}

class _FinishState extends State<_Finish> {
  final code = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> send() async {
    setState(() => busy = true);
    final typed = code.text;
    final e = await store.send('job:${widget.j.id}:done:$typed', (_) => store.api.updateJob(widget.j.id, status: JobStatus.completed, otp: typed));
    if (!mounted) return;
    if (e == null) {
      HapticFeedback.heavyImpact();
      toast(context, t('Job done.'));
      Navigator.pop(context);
    } else {
      setState(() {
        busy = false;
        error = errorText(e);
        code.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('Ask the customer for the code.'), style: ts(18, c: C.mute)),
        gap,
        TextField(
            controller: code,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            style: ts(34, w: 800, c: C.maroon, tab: true),
            onChanged: (_) => setState(() => error = null)),
        if (error != null) Text(error!, textAlign: TextAlign.center, style: ts(17, w: 700, c: C.redDeep)),
        gap,
        Btn(t('Finish the job'), icon: Icons.check, kind: Kind.green, busy: busy, onTap: code.text.length == 4 ? send : null),
      ]);
}
