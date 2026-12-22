import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/money/money.dart';

/// An amount with a minus as wide as a digit. With [signed] a plus stands before one that came in.
String walletAmount(WidgetRef ref, Money amount, {bool signed = false}) =>
    '${signed && amount.isPositive ? '+' : ''}${moneyText(ref, amount)}'.replaceFirst('-', '\u2212');

/// The title above a part of the wallet, with what can be done with that part.
class WalletSectionTitle extends StatelessWidget {
  const WalletSectionTitle(this.title, {super.key, this.end});

  final String title;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 14, 8, 0),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(title, style: AppType.heading)),
          ),
          ?end,
        ],
      ),
    ),
  );
}

/// A card of rows that are built only when they come into view, for a list that grows page by page.
class CardOfRows extends StatelessWidget {
  const CardOfRows({required this.count, required this.rowBuilder, super.key, this.indexOf});

  final int count;

  /// A row with a key of its own.
  final IndexedWidgetBuilder rowBuilder;

  /// Where the row with a key is now, so that it stays itself when others come before it.
  final int? Function(Key key)? indexOf;

  static const _radius = Radius.circular(20);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.all(_radius),
          boxShadow: colors.cardShadow,
        ),
        sliver: SliverList.builder(
          itemCount: count,
          findChildIndexCallback: indexOf,
          itemBuilder: (context, index) {
            final row = rowBuilder(context, index);
            final corners = BorderRadius.vertical(
              top: index == 0 ? _radius : Radius.zero,
              bottom: index == count - 1 ? _radius : Radius.zero,
            );
            return ClipRRect(
              key: row.key,
              borderRadius: corners,
              child: CustomPaint(
                foregroundPainter: index == 0 ? TopLight(corners, colors.sheen) : null,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: index == count - 1 ? null : Border(bottom: BorderSide(color: colors.line)),
                  ),
                  child: row,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// "Today", "Yesterday" or "Nov 6, 2026", in UTC as every date of the app.
String dayName(DateTime moment, {required DateTime now}) {
  DateTime dayOf(DateTime moment) {
    final utc = moment.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }

  return switch (dayOf(now).difference(dayOf(moment)).inDays) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => formatDate(moment),
  };
}

/// A row of money: what it was, a note, and at its end the amount with something small under it. Where there is no room for the
/// end, beside a large text or on a narrow phone, it goes under the note.
class MoneyRow extends StatelessWidget {
  const MoneyRow({
    required this.leading,
    required this.title,
    required this.note,
    required this.amount,
    super.key,
    this.under,
    this.received = false,
    this.minHeight = 66,
    this.minWidth = 0,
  });

  final Widget leading;
  final String title;
  final String note;
  final String amount;
  final Widget? under;

  /// Whether the amount came in, which is green.
  final bool received;
  final double minHeight;

  /// The least width of the row that leaves room for its end.
  final double minWidth;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, room) => _row(context, stacked: context.largeText || room.maxWidth < minWidth));

  Widget _row(BuildContext context, {required bool stacked}) {
    final colors = context.colors;
    final money = Text(
      amount,
      style: AppType.buttonSmall.tabular.copyWith(letterSpacing: 0, color: received ? colors.success : colors.ink),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppType.bodyStrong),
                  Text(note, style: AppType.small.copyWith(color: colors.inkFaint)),
                  if (stacked) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [money, ?under],
                    ),
                  ],
                ],
              ),
            ),
            if (!stacked) ...[
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [money, ?under],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Nothing to list yet, or why a part of the wallet could not be read. The rest of the page stays.
class WalletPartMessage extends StatelessWidget {
  const WalletPartMessage({required this.icon, required this.title, required this.text, super.key})
    : reference = null,
      onRetry = null;

  /// The part could not be read; [onRetry] reads it again.
  factory WalletPartMessage.failure(Object error, {required String title, required VoidCallback onRetry}) {
    final failure = error is Failure ? error : const InvalidResponseFailure();
    return WalletPartMessage._(
      icon: failure is NetworkFailure ? LucideIcons.wifiOff : LucideIcons.triangleAlert,
      title: title,
      text: failureText(failure),
      reference: failureReference(failure),
      onRetry: onRetry,
    );
  }

  const WalletPartMessage._({
    required this.icon,
    required this.title,
    required this.text,
    required this.reference,
    required this.onRetry,
  });

  final LucideIcon icon;
  final String title;
  final String text;

  /// The small print for the support, when the shop gave one.
  final String? reference;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 2, AppPage.side, 0),
    child: Surface(
      padding: EdgeInsets.fromLTRB(20, 22, 20, onRetry == null ? 22 : 8),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            IconTile(icon, size: 44, iconSize: 21),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: AppType.bodyStrong),
            const SizedBox(height: 2),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppType.small.copyWith(color: context.colors.inkSoft),
            ),
            if (reference case final reference?) ...[
              const SizedBox(height: 4),
              Text(
                reference,
                textAlign: TextAlign.center,
                style: AppType.caption.copyWith(color: context.colors.inkFaint),
              ),
            ],
            if (onRetry case final onRetry?) LinkButton('Try again', onTap: onRetry),
          ],
        ),
      ),
    ),
  );
}
