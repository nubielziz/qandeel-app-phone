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

/// One row of a card that is as long as its list. Each row draws its own part of the card, so that a list builds only the rows in
/// view, however many cards it has.
class CardRow extends StatelessWidget {
  const CardRow({required this.first, required this.last, required this.child, super.key});

  /// Whether the card begins or ends with this row.
  final bool first;
  final bool last;
  final Widget child;

  static const _radius = Radius.circular(20);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.vertical(top: first ? _radius : Radius.zero, bottom: last ? _radius : Radius.zero);
    return CustomPaint(
      painter: _CardPart(colors, corners, first: first, last: last),
      child: ClipRRect(
        borderRadius: corners,
        child: CustomPaint(
          foregroundPainter: first ? TopLight(corners, colors.sheen) : null,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: last ? null : Border(bottom: BorderSide(color: colors.line)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The ground and the shadow of a card, as much of them as lies behind one row.
class _CardPart extends CustomPainter {
  const _CardPart(this.colors, this.corners, {required this.first, required this.last});

  /// How far the card is drawn past the row, where it goes on or its shadow lies.
  static const _past = 24.0;

  final AppColors colors;
  final BorderRadius corners;
  final bool first;
  final bool last;

  @override
  void paint(Canvas canvas, Size size) {
    final row = Offset.zero & size;
    Rect grown(double sides, {required bool above, required bool below}) => Rect.fromLTRB(
      row.left - sides,
      row.top - (above ? _past : 0),
      row.right + sides,
      row.bottom + (below ? _past : 0),
    );
    final card = corners.toRRect(grown(0, above: !first, below: !last));
    canvas
      ..save()
      // With hard edges, or the page would shine through where two rows meet.
      ..clipRect(grown(_past, above: first, below: last), doAntiAlias: false);
    for (final shadow in colors.cardShadow) {
      canvas.drawRRect(card.shift(shadow.offset).inflate(shadow.spreadRadius), shadow.toPaint());
    }
    canvas
      ..drawRRect(card, Paint()..color = colors.surface)
      ..restore();
  }

  @override
  bool shouldRepaint(_CardPart old) => old.colors != colors || old.corners != corners;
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
