import 'art.dart';
export 'art.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../data/models.dart';
import 'theme.dart';

enum Kind { red, dark, green, white, quiet }

/// The one big button. Every screen has at most one red or green one.
class Btn extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final Kind kind;
  final IconData? icon;
  final bool full, small, busy;
  const Btn(this.text, {super.key, required this.onTap, this.kind = Kind.red, this.icon, this.full = true, this.small = false, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final off = onTap == null || busy;
    var (bg, fg) = switch (kind) { Kind.red => (C.red, C.white), Kind.dark => (C.maroon, C.butter), Kind.green => (C.leaf, C.white), Kind.white => (C.white, C.maroon), Kind.quiet => (const Color(0x144B0D16), C.maroon) };
    if (off && !busy) (bg, fg) = (const Color(0xFFE6D8C4), const Color(0xFF7B6259));
    final r = BorderRadius.circular(small ? 16 : 20);
    final body = Row(mainAxisSize: full ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (busy) ...[SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: fg)), const SizedBox(width: 12)] else if (icon != null) ...[AppIcon(icon!, size: small ? 22 : 26, color: fg), const SizedBox(width: 10)],
      Flexible(child: Text(busy ? t('Sending…') : text, textAlign: TextAlign.center, maxLines: 2, style: ts(small ? 17 : 20, w: 700, c: fg, h: 1.15))),
    ]);
    return Semantics(
        container: true,
        button: true,
        enabled: !off,
        label: text,
        excludeSemantics: true,
        onTap: off ? null : onTap,
        child: Material(
            color: bg,
            borderRadius: r,
            child: InkWell(
                borderRadius: r,
                onTap: off
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        onTap!();
                      },
                child: Container(constraints: BoxConstraints(minHeight: small ? 52 : 64), padding: EdgeInsets.symmetric(horizontal: small ? 16 : 20, vertical: 8), child: body))));
  }
}

/// A white card. Tappable when [onTap] is set.
class Box extends StatelessWidget {
  final Widget child;
  final Color color;
  final Color? edge;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final String? label;
  const Box({super.key, required this.child, this.color = C.white, this.edge, this.padding = const EdgeInsets.all(16), this.onTap, this.label});
  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(24);
    final box = Material(
        color: color,
        shape: RoundedRectangleBorder(borderRadius: r, side: edge == null ? BorderSide.none : BorderSide(color: edge!, width: 2.5)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child))));
    return onTap == null ? box : Semantics(button: true, container: true, label: label, child: box);
  }
}

class Tag extends StatelessWidget {
  final String text;
  final Color bg, fg;
  final IconData? icon;
  const Tag(this.text, {super.key, this.bg = C.blush, this.fg = C.maroon, this.icon});
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[AppIcon(icon!, size: 16, color: fg), const SizedBox(width: 5)],
        Flexible(child: Text(text, style: ts(15, w: 700, c: fg, h: 1.2))),
      ]));
}

/// A label above its value.
class Fact extends StatelessWidget {
  final String label, value;
  final IconData? icon;
  const Fact(this.label, this.value, {super.key, this.icon});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 12, top: 3), child: AppIcon(icon!, size: 24, color: C.red)),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: ts(15, c: C.mute)), Text(value, style: ts(19, w: 650, c: C.maroon))])),
      ]));
}

class Head extends StatelessWidget {
  final String text;
  final String? sub;
  const Head(this.text, {super.key, this.sub});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(text, style: ts(23, w: 750, c: C.maroon, h: 1.15))),
        if (sub != null) Text(sub!, style: ts(16, c: C.mute)),
      ]));
}

/// Big minus and plus around a number.
class Stepper2 extends StatelessWidget {
  final int value, min, max;
  final ValueChanged<int> onChanged;
  final String name;
  final bool big;
  const Stepper2({super.key, required this.value, required this.onChanged, required this.name, this.min = 0, this.max = 999, this.big = false});
  @override
  Widget build(BuildContext context) {
    final s = big ? 68.0 : 52.0;
    Widget b(IconData i, String label, int to) {
      final off = to < min || to > max;
      return Semantics(
          container: true,
          button: true,
          enabled: !off,
          label: '$label $name',
          child: Material(
              color: off ? const Color(0xFFF0E7D8) : C.maroon,
              shape: const CircleBorder(),
              child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: off
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          onChanged(to);
                        },
                  child: SizedBox(width: s, height: s, child: AppIcon(i, color: off ? const Color(0xFFB5A38F) : C.butter, size: s * .5)))));
    }

    return Row(mainAxisSize: MainAxisSize.min, children: [
      b(Icons.remove, t('Less'), value - 1),
      ConstrainedBox(constraints: BoxConstraints(minWidth: big ? 96 : 56), child: Text('$value', textAlign: TextAlign.center, style: ts(big ? 52 : 28, w: 800, c: C.maroon, tab: true))),
      b(Icons.add, t('More'), value + 1),
    ]);
  }
}

/// Rebuilds its child every second, for countdowns.
class Every extends StatefulWidget {
  final WidgetBuilder builder;
  const Every(this.builder, {super.key});

  /// Widget tests stop the clock so they can settle.
  static bool still = false;
  @override
  State<Every> createState() => _EveryState();
}

class _EveryState extends State<Every> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    if (!Every.still) timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// The tyre picture for a product. [item] is null for a product not in stock.
class TyrePic extends StatelessWidget {
  final StockItem? item;
  final double size;
  const TyrePic(this.item, {super.key, this.size = 64});

  static String asset(StockItem? s) {
    if (s == null) return 'car';
    if (s.type == ProductType.tube) return 'tube';
    if (s.condition != Condition.brandNew) return 'retread';
    return switch (s.segment) {
      Segment.twoWheeler || Segment.threeWheeler => 'bike',
      Segment.passengerCar => 'car',
      Segment.scv || Segment.lcv => 'scv',
      Segment.hcv => 'truck',
      Segment.tractor || Segment.otr => 'otr',
    };
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: Image.asset('assets/img/t-${asset(item)}.webp', width: size, height: size, fit: BoxFit.contain, errorBuilder: (_, _, _) => SizedBox(width: size, height: size, child: const AppIcon(Icons.tire_repair, color: C.mute))));
}

String segmentName(Segment s) => switch (s) {
      Segment.twoWheeler => t('Bike & scooter'),
      Segment.threeWheeler => t('Auto'),
      Segment.passengerCar => t('Car'),
      Segment.scv => t('Small commercial'),
      Segment.lcv => t('Light commercial'),
      Segment.hcv => t('Truck & bus'),
      Segment.tractor => t('Tractor'),
      Segment.otr => t('Off-road (OTR)'),
    };

/// Retread, refurbished and used stock is never allowed to look new.
Widget? conditionTag(StockItem? s) => switch (s?.condition) {
      null || Condition.brandNew => null,
      Condition.retread => Tag(t('RETREAD — not new'), bg: C.marigold),
      Condition.refurbished => Tag(t('REFURBISHED — not new'), bg: C.marigold),
      Condition.used => Tag(t('USED — not new'), bg: C.marigold),
    };

String skuTitle(StockItem s) => s.type == ProductType.tube ? '${s.brandName} ${t('Tube')}' : '${s.brandName} ${s.name}';

/// A bottom sheet with a title and a close button, used for every small task.
Future<T?> sheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: C.butter,
    constraints: const BoxConstraints(maxWidth: 640),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Padding(padding: const EdgeInsets.only(top: 8), child: Semantics(header: true, child: Text(title, style: ts(24, w: 750, c: C.maroon, h: 1.15))))),
                IconButton(onPressed: () => Navigator.pop(c), tooltip: t('Close'), iconSize: 30, color: C.maroon, constraints: const BoxConstraints(minWidth: 52, minHeight: 52), icon: const AppIcon(Icons.close)),
              ]),
              const SizedBox(height: 8),
              builder(c),
            ]))));

/// A short message above everything, sheets and alerts included.
final notice = ValueNotifier<({String text, bool bad})?>(null);
Timer? _noticeTimer;

void toast(BuildContext? context, String text, {bool bad = false}) {
  _noticeTimer?.cancel();
  notice.value = (text: text, bad: bad);
  _noticeTimer = Timer(Duration(milliseconds: bad ? 6000 : 2200), () => notice.value = null);
}

void clearNotice() {
  _noticeTimer?.cancel();
  notice.value = null;
}

class Notice extends StatelessWidget {
  const Notice({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: notice,
      // Taps go through it: a message must never stand between a hand and a button.
      builder: (context, n, _) => n == null
          ? const SizedBox()
          : IgnorePointer(
              child: SafeArea(
                  child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Semantics(
                              liveRegion: true,
                              child: Material(
                                  color: n.bad ? C.redDeep : C.rubber,
                                  elevation: 6,
                                  borderRadius: BorderRadius.circular(18),
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        AppIcon(n.bad ? Icons.error_outline : Icons.check_circle, color: C.white),
                                        const SizedBox(width: 10),
                                        Flexible(child: Text(n.text, style: ts(17, w: 650, c: C.white))),
                                      ])))))))));
}

/// A card for a list with nothing in it.
class Nothing extends StatelessWidget {
  final String art, text;
  const Nothing(this.art, this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Box(child: Column(children: [Picture(art), const SizedBox(height: 8), Text(text, textAlign: TextAlign.center, style: ts(19, c: C.mute))]));
}

/// A page that could not be loaded.
class Failed extends StatelessWidget {
  final String text;
  final VoidCallback retry;
  const Failed(this.text, this.retry, {super.key});
  @override
  Widget build(BuildContext context) => Center(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Picture('oops'),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: ts(19, c: C.maroon)),
            const SizedBox(height: 10),
            Btn(t('Try again'), onTap: retry),
          ])));
}
