import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/price_change.dart';

const _tile = 42.0;
const _padding = EdgeInsets.all(14);

/// The whole days between [moment] and [now]. A day is one of UTC, as every date of the app.
int _daysAgo(DateTime moment, DateTime now) {
  DateTime day(DateTime time) => DateTime.utc(time.toUtc().year, time.toUtc().month, time.toUtc().day);
  return day(now).difference(day(moment)).inDays;
}

/// The title over a notification that is the first of its day; null for the others and for today, which needs none.
/// [above] is when the notification before it in the list came.
String? dayTitle(DateTime moment, {required DateTime? above, required DateTime now}) {
  final days = _daysAgo(moment, now);
  if (days <= 0 || (above != null && _daysAgo(above, now) == days)) return null;
  return days == 1 ? 'Yesterday' : formatDate(moment);
}

/// "5:45 PM UTC": [formatDateTime] without its day, which stands over the row.
String _timeOf(DateTime moment) => formatDateTime(moment).substring(formatDate(moment).length + 2);

String? _nameOf(NotificationCategory category) => switch (category) {
  NotificationCategory.announcement => 'Announcement',
  NotificationCategory.marketing => 'Offers',
  NotificationCategory.order => 'Order',
  NotificationCategory.payment => 'Payment',
  NotificationCategory.wallet => 'Wallet',
  NotificationCategory.billing => 'Billing',
  NotificationCategory.support => 'Support',
  NotificationCategory.account => 'Account',
  NotificationCategory.alert => 'Alert',
  NotificationCategory.price => 'Price update',
  NotificationCategory.unknown => null,
};

/// What happened says more than its category, where the API names it.
(LucideIcon, Tone?) _markOf(NotificationItem item) => switch (item.event) {
  'order.completed' => (LucideIcons.circleCheck, Tone.success),
  'order.failed' => (LucideIcons.rotateCcw, Tone.danger),
  'deposit.approved' => (LucideIcons.arrowDownLeft, Tone.success),
  'invoice.paid' => (LucideIcons.receipt, Tone.success),
  'wallet.low_balance' => (LucideIcons.wallet, Tone.warning),
  _ => switch (item.category) {
    NotificationCategory.announcement => (LucideIcons.megaphone, null),
    NotificationCategory.marketing => (LucideIcons.badgeDollarSign, null),
    NotificationCategory.order => (LucideIcons.clipboardList, null),
    NotificationCategory.payment => (LucideIcons.creditCard, null),
    NotificationCategory.wallet => (LucideIcons.wallet, null),
    NotificationCategory.billing => (LucideIcons.receipt, null),
    NotificationCategory.support => (LucideIcons.headset, null),
    NotificationCategory.account => (LucideIcons.userRound, null),
    NotificationCategory.alert => (LucideIcons.triangleAlert, Tone.warning),
    NotificationCategory.price => (LucideIcons.tag, Tone.accent),
    NotificationCategory.unknown => (LucideIcons.bell, null),
  },
};

/// One notification as a card: what it is about, when it came, what it says, and the prices of a price notice.
class NotificationRow extends StatelessWidget {
  const NotificationRow(this.item, {required this.onTap, required this.onPrice, super.key});

  final NotificationItem item;

  /// Null where a tap does nothing: the notification is read and leads nowhere.
  final VoidCallback? onTap;

  /// Opens the service of one price; null for a service without a page.
  final VoidCallback? Function(PriceLine line) onPrice;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (icon, tone) = _markOf(item);
    final card = Padding(
      padding: _padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon, tone: tone, size: _tile, iconSize: 21, round: false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [?_nameOf(item.category), _timeOf(item.createdAt)].join(' · '),
                        style: AppType.caption.copyWith(color: colors.inkFaint),
                      ),
                    ),
                    if (item.isUnread) ...[const SizedBox(width: 8), const _UnreadDot()],
                  ],
                ),
                const SizedBox(height: 1),
                Text(item.title, style: AppType.bodyStrong),
                if (item.prices.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  _Prices(item, onPrice: onPrice),
                ] else if (item.body.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(item.body, style: AppType.small.copyWith(color: colors.inkSoft)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return Surface(
      clips: true,
      child: onTap == null
          // One part for a screen reader, in which the prices stay buttons of their own.
          ? Semantics(container: true, child: card)
          : Pressable(onTap: onTap, row: true, radius: BorderRadius.circular(20), child: card),
    );
  }
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Unread',
    child: Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: context.colors.primary, shape: BoxShape.circle),
    ),
  );
}

/// The services of a price notice with their old and new prices. A long notice shows its first ones until it is opened.
class _Prices extends StatefulWidget {
  const _Prices(this.item, {required this.onPrice});

  static const _first = 3;

  final NotificationItem item;
  final VoidCallback? Function(PriceLine line) onPrice;

  @override
  State<_Prices> createState() => _PricesState();
}

class _PricesState extends State<_Prices> with AutomaticKeepAliveClientMixin {
  bool _open = false;

  /// What was opened stays open while the person scrolls on.
  @override
  bool get wantKeepAlive => _open;

  void _show() {
    setState(() => _open = true);
    updateKeepAlive();
  }

  Widget _cards(Iterable<PriceLine> lines) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [for (final line in lines) _Price(line, onTap: widget.onPrice(line))],
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final prices = widget.item.prices;
    final more = widget.item.moreServices;
    // One hidden price would take no more room than the button that shows it.
    final first = prices.length > _Prices._first + 1 ? _Prices._first : prices.length;
    final folds = first < prices.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cards(prices.take(first)),
        if (folds)
          Opening(
            child: _open ? Padding(padding: const EdgeInsets.only(top: 8), child: _cards(prices.skip(first))) : null,
          ),
        if (folds && !_open)
          LinkButton('Show ${prices.length - first} more', onTap: _show)
        else if (more > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'And ${formatNumber(more)} more on the services page',
              style: AppType.small.copyWith(color: context.colors.inkSoft),
            ),
          ),
      ],
    );
  }
}

class _Price extends ConsumerWidget {
  const _Price(this.line, {required this.onTap});

  final PriceLine line;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final (before, now) = (moneyText(ref, line.previousPrice), moneyText(ref, line.price));
    final cheaper = line.direction == PriceDirection.down;
    final change = switch (line.changePercent) {
      final percent? when line.direction != PriceDirection.same => '$percent% ${cheaper ? 'lower' : 'higher'}',
      _ => null,
    };
    final tone = cheaper ? colors.success : colors.danger;
    final corners = BorderRadius.circular(14);
    final card = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: colors.ink.withValues(alpha: 0.04), borderRadius: corners),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(line.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppType.smallMedium),
          const SizedBox(height: 4),
          Semantics(
            label: ['Was $before', 'now $now', ?change].join(', '),
            excludeSemantics: true,
            // Beside each other where there is room, else under each other.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 2,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 8,
                  children: [
                    Text(
                      before,
                      style: AppType.small.tabular.copyWith(
                        color: colors.inkFaint,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    Text(now, style: AppType.price.tabular.copyWith(fontSize: 18, height: 22 / 18)),
                  ],
                ),
                if (change != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.flip(
                        flipY: !cheaper,
                        child: AppIcon(LucideIcons.trendingDown, size: 14, color: tone),
                      ),
                      const SizedBox(width: 4),
                      Text(change, style: AppType.captionStrong.copyWith(color: tone)),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return onTap == null ? card : Pressable(onTap: onTap, radius: corners, child: card);
  }
}

/// The shapes of a few notifications, each as high as one with a line of text.
class NotificationBones extends StatelessWidget {
  const NotificationBones({super.key});

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading your notifications',
    child: Column(
      spacing: 10,
      children: [
        for (final width in const [0.78, 0.9, 0.62, 0.84, 0.7])
          Surface(
            padding: _padding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Bone(width: _tile, height: _tile, radius: 13),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 2 + [AppType.caption, AppType.bodyStrong, AppType.small].map(context.lineOf).reduce(_sum),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Bone(width: 92, height: 9),
                        FractionallySizedBox(widthFactor: width, child: const Bone(height: 12)),
                        FractionallySizedBox(widthFactor: width * 0.8, child: const Bone(height: 10)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  static double _sum(double a, double b) => a + b;
}
