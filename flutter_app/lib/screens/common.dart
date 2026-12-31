import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/i18n.dart';
import '../core/store.dart';
import '../data/api.dart';
import '../data/models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

/// A scrolling page that stays readable on a computer.
class Screen extends StatelessWidget {
  final List<Widget> children;
  final Widget? bottom;
  const Screen({super.key, required this.children, this.bottom});
  @override
  Widget build(BuildContext context) {
    Widget narrow(Widget c) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: SizedBox(width: double.infinity, child: c)));
    return Column(children: [
      Expanded(child: RefreshIndicator(onRefresh: store.refresh, color: C.red, child: ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 28), children: [for (final c in children) narrow(c)]))),
      if (bottom != null) Material(color: C.white, elevation: 8, child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 12), child: narrow(bottom!)))),
    ]);
  }
}

const gap = SizedBox(height: 10);

/// The top of a page that covers the tabs, with the app's own back button.
AppBar pageBar(BuildContext context, String title) => AppBar(
    backgroundColor: C.butter,
    surfaceTintColor: Colors.transparent,
    foregroundColor: C.maroon,
    leading: IconButton(tooltip: t('Back'), iconSize: 30, color: C.maroon, icon: const AppIcon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
    title: Text(title, style: ts(22, w: 800, c: C.maroon)));

/// Stock changes that did not go through. It stays until the vendor has read it.
class RefusedNotice extends StatelessWidget {
  const RefusedNotice({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) => _card());

  Widget _card() => Box(
      color: C.blush,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('A stock change was not saved'), style: ts(20, w: 750, c: C.redDeep)),
        for (final r in store.refused)
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(r['tyre'] != null ? '${r['tyre']}' : t('{n} changes from another sign-in were not sent.', {'n': r['lost']!}), style: ts(17, w: 700, c: C.maroon))),
        const SizedBox(height: 6),
        Text(t('Please check the count and set it again.'), style: ts(16, c: C.maroon)),
        const SizedBox(height: 10),
        Btn(t('OK, I will check'), kind: Kind.dark, small: true, onTap: store.seenRefused),
      ]));
}

String wayText(PartnerOrder o) => switch (o.way) {
      Way.customerCollects => t('Customer comes to your shop'),
      Way.youDeliver => t('You deliver to the customer'),
      Way.runnerCollects => o.destination.type == DestinationType.deliverToCustomer ? t('Tyre It driver will collect') : t('Tyre It runner will collect'),
      Way.fittedHere => t('Fitted at your shop. Tyre It brings the vehicle.'),
    };

IconData wayIcon(PartnerOrder o) => switch (o.way) {
      Way.customerCollects => Icons.storefront,
      Way.youDeliver => Icons.delivery_dining,
      Way.runnerCollects => Icons.directions_run,
      Way.fittedHere => Icons.build,
    };

Tag stageTag(PartnerOrder o) {
  final change = store.unseenFor(o.id);
  if (change != null) {
    final text = switch (change.kind) { EventKind.orderCancelled => t('Cancelled — see'), EventKind.changeRequest => t('Return asked — see'), _ => t('Changed — see') };
    return Tag(text, bg: C.red, fg: C.white, icon: Icons.priority_high);
  }
  final back = store.returnFor(o.id);
  if (back != null) {
    return Tag(switch (back.type) { ChangeType.returned => t('Return'), ChangeType.replacement => t('Replacement'), ChangeType.sizeExchange => t('Size change') }, bg: C.marigold, icon: Icons.assignment_return);
  }
  return switch (o.status) {
    PartStatus.awaitingConfirmation => Tag(t('Stock question'), bg: C.red, fg: C.white),
    PartStatus.reserved => Tag(t('Customer is paying')),
    PartStatus.placed => Tag(t('New'), bg: C.red, fg: C.white),
    PartStatus.accepted => Tag(t('To pack'), bg: C.marigold),
    PartStatus.ready => Tag(t('Ready'), bg: C.mint, fg: C.leaf),
    PartStatus.inTransit => Tag(t('On the way'), bg: C.mint, fg: C.leaf),
    PartStatus.fulfilled || PartStatus.completed => Tag(t('Done'), bg: C.mint, fg: C.leaf, icon: Icons.check),
    PartStatus.rejected => Tag(t('You said no')),
    PartStatus.cancelled => Tag(t('Cancelled')),
  };
}

/// "Today by 2:30 pm", or the customer's slot when no time is set yet.
String readyByText(PartnerOrder o, DateTime now) {
  final by = o.readyBy;
  if (by != null) return t('{day} by {time}', {'day': day(by, now), 'time': clock(by)});
  // Before payment there is no deadline yet, only the time the customer picked.
  final date = DateTime.tryParse(o.date);
  final hm = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(o.slot);
  if (date != null && hm != null) {
    final at = DateTime(date.year, date.month, date.day, int.parse(hm[1]!), int.parse(hm[2]!));
    return t('{day} by {time}', {'day': day(at, now), 'time': clock(at)});
  }
  return [if (date != null) day(date, now), o.slot == 'asap' ? t('as soon as possible') : o.slot].join(', ');
}

bool isLate(PartnerOrder o, DateTime now) => o.status == PartStatus.accepted && o.readyBy != null && o.readyBy!.isBefore(now);

/// "4 × CEAT Milaze X3" with the size under it.
class LineRow extends StatelessWidget {
  final OrderLine line;
  final double pic;
  const LineRow(this.line, {super.key, this.pic = 64});
  @override
  Widget build(BuildContext context) {
    final item = store.bySku(line.sku);
    final tag = conditionTag(item);
    return Row(children: [
      TyrePic(item, size: pic),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${line.qty} × ${item == null ? line.name : skuTitle(item)}', style: ts(19, w: 750, c: C.maroon)),
        Text(line.size, style: ts(19, c: C.maroon, tab: true)),
        if (tag != null) Padding(padding: const EdgeInsets.only(top: 4), child: tag),
      ])),
    ]);
  }
}

String errorText(ApiCode c) => switch (c) {
      ApiCode.offline => t('No internet. Nothing was sent. Try again.'),
      ApiCode.invalidState || ApiCode.conflict || ApiCode.notFound => t('This order has changed. Look at it again.'),
      ApiCode.outOfStock => t('Your stock shows fewer tyres than this order. Update stock or call Tyre It.'),
      ApiCode.otpInvalid => t('Wrong code. Ask again.'),
      ApiCode.otpLocked => t('Too many wrong codes. Wait 15 minutes or call Tyre It.'),
      ApiCode.notInvited || ApiCode.forbidden => t('This number is not invited yet. Call Tyre It.'),
      ApiCode.accountDisabled => t('This account is stopped. Call Tyre It.'),
      ApiCode.rateLimited => t('Too many tries. Wait a few minutes.'),
      ApiCode.unauthenticated => t('Please sign in again.'),
      ApiCode.validation => t('Something was not right. Check and try again.'),
      ApiCode.conditionDisabled => t('These tyres cannot be sold yet.'),
      ApiCode.stockChanged => t('Please check the count and set it again.'),
      ApiCode.unavailable || ApiCode.internal || ApiCode.idempotencyInProgress || ApiCode.paymentProvider => t('Tyre It is not answering. Try again in a minute.'),
      ApiCode.other => t('It did not work. Try again in a minute.'),
    };

Future<void> openUrl(BuildContext context, String url) async {
  try {
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return;
  } catch (_) {/* shown below */}
  if (context.mounted) toast(context, t('This phone could not open it.'), bad: true);
}

/// Tyre It's own support line comes from the server's settings.
void callSupport(BuildContext context) {
  final phone = store.data?.config.supportPhone ?? '';
  phone.isEmpty ? toast(context, t('Support number will be added before launch.')) : openUrl(context, 'tel:$phone');
}
