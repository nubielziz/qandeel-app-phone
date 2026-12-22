import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';

/// The words and the icon of what a ticket is about.
extension TopicLook on TicketCategory {
  /// The topics a new ticket can have, in the order the forms offer them.
  static final List<TicketCategory> offered = [
    for (final topic in TicketCategory.values)
      if (topic != TicketCategory.unknown) topic,
  ];

  String get title => switch (this) {
    TicketCategory.refund => 'Refund',
    TicketCategory.delay => 'Order delay',
    TicketCategory.failedUnlock => 'Failed unlock',
    TicketCategory.billing => 'Billing or payment',
    TicketCategory.wrongImei => 'Wrong IMEI entered',
    TicketCategory.howto => 'How do I…?',
    TicketCategory.presale => 'A question before I buy',
    TicketCategory.other || TicketCategory.unknown => 'Something else',
  };

  LucideIcon get icon => switch (this) {
    TicketCategory.refund => LucideIcons.rotateCcw,
    TicketCategory.delay => LucideIcons.hourglass,
    TicketCategory.failedUnlock => LucideIcons.lockKeyhole,
    TicketCategory.billing => LucideIcons.creditCard,
    TicketCategory.wrongImei => LucideIcons.hash,
    TicketCategory.howto => LucideIcons.bookOpen,
    TicketCategory.presale => LucideIcons.shoppingCart,
    TicketCategory.other || TicketCategory.unknown => LucideIcons.circleQuestionMark,
  };
}

/// The tiles that start a ticket about the most common troubles. The form offers every topic.
class TopicTiles extends StatelessWidget {
  const TopicTiles({required this.onTap, super.key});

  static const _topics = [
    TicketCategory.delay,
    TicketCategory.failedUnlock,
    TicketCategory.refund,
    TicketCategory.billing,
    TicketCategory.wrongImei,
    TicketCategory.other,
  ];
  static const _gap = 10.0;

  /// The least width of a tile at the normal text size: "Something" fits on one line.
  static const _least = 98.0;

  final ValueChanged<TicketCategory> onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final least = MediaQuery.textScalerOf(context).scale(_least);
      final columns = ((room.maxWidth + _gap) / (least + _gap)).floor().clamp(1, 3);
      return Column(
        spacing: _gap,
        children: [
          for (var first = 0; first < _topics.length; first += columns)
            IntrinsicHeight(
              child: Row(
                spacing: _gap,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final topic in _topics.skip(first).take(columns))
                    Expanded(
                      child: _Tile(topic, wide: columns == 1, onTap: () => onTap(topic)),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.topic, {required this.wide, required this.onTap});

  final TicketCategory topic;

  /// Alone in its row, where a large text needs the whole width: the icon then stands beside the words.
  final bool wide;
  final VoidCallback onTap;

  static const _radius = 18.0;

  @override
  Widget build(BuildContext context) {
    final icon = AppIcon(topic.icon, size: 22, color: context.colors.accentInk);
    final words = Text(topic.title, style: AppType.service);
    return Pressable(
      onTap: onTap,
      radius: BorderRadius.circular(_radius),
      child: Surface(
        radius: _radius,
        padding: const EdgeInsets.all(13),
        child: wide
            ? Row(
                children: [
                  icon,
                  const SizedBox(width: 13),
                  Expanded(child: words),
                ],
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 66),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    icon,
                    Padding(padding: const EdgeInsets.only(top: 6), child: words),
                  ],
                ),
              ),
      ),
    );
  }
}
