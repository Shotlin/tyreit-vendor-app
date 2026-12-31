import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'common.dart';

/// Opening and closing need the server's yes; says so if it does not come.
Future<bool> _tell(Future<void> Function() call, {required String done}) async {
  final e = await store.send('shop:${uuid()}', (_) => call());
  toast(null, e == null ? done : errorText(e), bad: e != null);
  return e == null;
}

/// Midnight tonight in India, when "closed for today" ends.
DateTime endOfToday(DateTime now) {
  const india = Duration(hours: 5, minutes: 30);
  final there = now.toUtc().add(india);
  return DateTime.utc(there.year, there.month, there.day + 1).subtract(india).toLocal();
}

String _shopWords(Availability a, DateTime now) {
  String when(DateTime d) => sameDate(d, now) ? clock(d) : '${day(d, now)}, ${clock(d)}';
  final opens = a.nextOpenAt ?? a.pausedUntil;
  return switch (a.reason) {
    ShopState.open => t('New orders will ring.'),
    ShopState.holiday => t('Holiday today.'),
    ShopState.closedDay => t('Your weekly day off.'),
    ShopState.paused || ShopState.outsideHours => opens == null ? t('No new orders now.') : t('Opens again {time}', {'time': when(opens)}),
  };
}

/// Always on Today: whether the shop is open, and the one button to change it.
class ShopStatus extends StatelessWidget {
  const ShopStatus({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _row(context));

  Widget _row(BuildContext context) {
    final a = store.data?.availability ?? const Availability();
    return Box(
        color: a.openNow ? C.mint : C.blush,
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(children: [
          Icon(a.openNow ? Icons.storefront : Icons.door_front_door, color: a.openNow ? C.leaf : C.redDeep, size: 30),
          const SizedBox(width: 10),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.openNow ? t('Shop is open') : t('Shop is closed'), style: ts(19, w: 800, c: a.openNow ? C.maroon : C.redDeep)),
            Text(_shopWords(a, store.now()), style: ts(15, c: C.maroon)),
          ])),
          const SizedBox(width: 8),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: C.white, foregroundColor: C.maroon, minimumSize: const Size(64, 48), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: () => switch (a.reason) {
                    ShopState.open => closeSheet(context),
                    ShopState.paused => _tell(() => store.api.pause(null), done: t('Your shop is open again.')),
                    _ => hoursPage(context),
                  },
              child: Text(a.reason == ShopState.open ? t('Close') : a.reason == ShopState.paused ? t('Open now') : t('Hours'), style: ts(17, w: 800, c: C.maroon))),
        ]));
  }
}

Future<void> closeSheet(BuildContext context) => sheet(context, title: t('Close the shop'), builder: (sheetContext) {
      Widget choose(String label, DateTime Function() until) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Btn(label, kind: Kind.white, onTap: () {
            Navigator.pop(sheetContext);
            _tell(() => store.api.pause(until()), done: t('Shop closed. It will open again by itself.'));
          }));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('New orders will not come. Orders you accepted stay.'), style: ts(17, c: C.mute)),
        gap,
        choose(t('For 30 minutes'), () => store.now().add(const Duration(minutes: 30))),
        choose(t('For 1 hour'), () => store.now().add(const Duration(hours: 1))),
        choose(t('For the rest of today'), () => endOfToday(store.now())),
        Btn(t('Holiday or weekly off'), kind: Kind.quiet, small: true, icon: Icons.event, onTap: () {
          Navigator.pop(sheetContext);
          hoursPage(context);
        }),
      ]);
    });

Future<void> hoursPage(BuildContext context) => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const HoursPage()));

/// Weekly hours and planned holidays.
class HoursPage extends StatefulWidget {
  const HoursPage({super.key});
  @override
  State<HoursPage> createState() => _HoursState();
}

class _HoursState extends State<HoursPage> {
  /// Edited hours not yet saved.
  List<DayHours>? edited;
  bool busy = false;

  List<DayHours> get week {
    final saved = store.data?.availability.week ?? const <DayHours>[];
    // Monday first, as a shop reads its week.
    return [for (final d in const [1, 2, 3, 4, 5, 6, 0]) (edited ?? saved).firstWhere((h) => h.day == d, orElse: () => DayHours(day: d))];
  }

  static List<String> get _names => [t('Sunday'), t('Monday'), t('Tuesday'), t('Wednesday'), t('Thursday'), t('Friday'), t('Saturday')];

  void change(DayHours d) => setState(() => edited = [for (final h in week) h.day == d.day ? d : h]);

  Future<void> pick(DayHours d, {required bool opening}) async {
    final now = opening ? d.from : d.to;
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(now.substring(0, 2)), minute: int.parse(now.substring(3))));
    if (picked == null || !mounted) return;
    final text = '${'${picked.hour}'.padLeft(2, '0')}:${'${picked.minute}'.padLeft(2, '0')}';
    change(opening ? d.copy(from: text) : d.copy(to: text));
  }

  Future<void> save() async {
    final days = week;
    if (days.any((d) => d.open && d.to.compareTo(d.from) <= 0)) return toast(context, t('Closing time must be after opening time.'), bad: true);
    setState(() => busy = true);
    final ok = await _tell(() => store.api.setWeek(days), done: t('Hours saved.'));
    if (mounted) {
      setState(() {
        busy = false;
        if (ok) edited = null;
      });
    }
  }

  Future<void> addHoliday() async {
    final today = store.now();
    final picked = await showDatePicker(context: context, initialDate: today, firstDate: today, lastDate: today.add(const Duration(days: 365)));
    if (picked == null) return;
    final list = [for (final h in store.data!.availability.holidays) if (h.date != dateKey(picked)) h, Holiday(dateKey(picked))]..sort((a, b) => a.date.compareTo(b.date));
    await _tell(() => store.api.setHolidays(list), done: t('Holiday added.'));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: C.butter,
      appBar: AppBar(backgroundColor: C.butter, surfaceTintColor: Colors.transparent, foregroundColor: C.maroon, title: Text(t('Shop hours'), style: ts(22, w: 800, c: C.maroon))),
      body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final holidays = store.data?.availability.holidays ?? const <Holiday>[];
            return Screen(bottom: edited == null ? null : Btn(t('Save hours'), kind: Kind.green, icon: Icons.check, busy: busy, onTap: save), children: [
              for (final d in week) ...[
                Box(
                    padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                    child: Column(children: [
                      SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: C.leaf,
                          value: d.open,
                          title: Text(_names[d.day], style: ts(19, w: 750, c: C.maroon)),
                          subtitle: d.open ? null : Text(t('Closed'), style: ts(15, c: C.redDeep)),
                          onChanged: (v) => change(d.copy(open: v))),
                      if (d.open)
                        Row(children: [
                          Expanded(child: Btn(_time(d.from), kind: Kind.quiet, small: true, onTap: () => pick(d, opening: true))),
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(t('to'), style: ts(16, c: C.mute))),
                          Expanded(child: Btn(_time(d.to), kind: Kind.quiet, small: true, onTap: () => pick(d, opening: false))),
                        ]),
                    ])),
                gap,
              ],
              Text(t('Holidays'), style: ts(22, w: 800, c: C.maroon)),
              gap,
              for (final h in holidays) ...[
                Box(
                    padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                    child: Row(children: [
                      Expanded(child: Text(day(DateTime.parse(h.date), store.now()), style: ts(19, w: 700, c: C.maroon))),
                      IconButton(
                          tooltip: t('Remove'),
                          iconSize: 28,
                          color: C.redDeep,
                          icon: const Icon(Icons.close),
                          onPressed: () => _tell(() => store.api.setHolidays([for (final x in holidays) if (x.date != h.date) x]), done: t('Holiday removed.'))),
                    ])),
                gap,
              ],
              Btn(t('Add a holiday'), kind: Kind.white, icon: Icons.event, onTap: addHoliday),
            ]);
          }));

  static String _time(String hhmm) => clock(DateTime(2000, 1, 1, int.parse(hhmm.substring(0, 2)), int.parse(hhmm.substring(3))));
}
