import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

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
          Expanded(child: Heading(Text(title, style: AppType.heading))),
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
