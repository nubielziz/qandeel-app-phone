import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:material_ui/material_ui.dart';

/// Something that happened to an order, in the words of its page. [amount] is told in place of the time, and [note] is what the shop
/// wrote about it.
@immutable
final class OrderMoment {
  const OrderMoment(this.title, this.at, {this.amount, this.note});

  static const rejected = 'Rejected';

  final String title;
  final DateTime at;
  final String? amount;
  final String? note;
}

/// The day an order was over and how long a completed one took: "Nov 9, 2026, in 4 min".
String? endedText(OrderStatus status, {required DateTime placed, required DateTime? ended}) {
  if (ended == null) return null;
  final day = formatDate(ended);
  if (status != OrderStatus.completed) return day;
  final minutes = ended.difference(placed).inMinutes;
  return '$day, in ${minutes < 1 ? 'less than a minute' : formatMinutes(minutes)}';
}

/// The way of an order: what happened, the stage it is at now, and what follows.
class OrderSteps extends ConsumerStatefulWidget {
  const OrderSteps(this.moments, {required this.status, super.key});

  final List<OrderMoment> moments;
  final OrderStatus status;

  @override
  ConsumerState<OrderSteps> createState() => _OrderStepsState();
}

class _OrderStepsState extends ConsumerState<OrderSteps> {
  /// The steps say how long ago something happened.
  late final Timer _minute;

  @override
  void initState() {
    super.initState();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _minute.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final OrderSteps(:moments, :status) = widget;
    final now = ref.watch(clockProvider)();
    return Surface(
      padding: const EdgeInsets.all(16),
      child: StepList([
        for (final OrderMoment(:title, :at, :amount, :note) in moments)
          OrderStep(
            title,
            state: title == OrderMoment.rejected ? StepPhase.refused : StepPhase.done,
            end: amount ?? formatRelativeTime(at, now: now),
            note: note,
          ),
        ...switch (status) {
          OrderStatus.pending => const [
            OrderStep('Pending', state: StepPhase.now, end: 'Now'),
            OrderStep('Processing', state: StepPhase.next, end: 'Next'),
            OrderStep('Completed', state: StepPhase.next),
          ],
          OrderStatus.processing => const [
            OrderStep('Processing', state: StepPhase.now, end: 'Now'),
            OrderStep('Completed', state: StepPhase.next, end: 'Next'),
          ],
          OrderStatus.completed || OrderStatus.rejected || OrderStatus.unknown => const [],
        },
      ]),
    );
  }
}

/// A card of names and values, with a line between them.
class OrderCard extends StatelessWidget {
  const OrderCard({
    required this.rows,
    super.key,
    this.title,
    this.text,
    this.head,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 6),
  });

  final String? title;

  /// A few words under the title.
  final String? text;

  /// In place of [title], with a button beside it.
  final Widget? head;
  final List<Widget> rows;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final line = SizedBox(height: 1, child: ColoredBox(color: colors.line));
    return Surface(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?head,
          if (title case final title?) Semantics(header: true, child: Text(title, style: AppType.subheading)),
          if (text case final text?) ...[
            const SizedBox(height: 6),
            Text(text, style: AppType.body.copyWith(color: colors.inkSoft)),
            Padding(padding: const EdgeInsets.only(top: 14, bottom: 4), child: rows.isEmpty ? null : line),
          ],
          for (final (index, row) in rows.indexed) ...[if (index > 0) line, row],
        ],
      ),
    );
  }
}

/// A name and its value. Large words stand under each other where they do not fit beside each other, so none is broken.
class OrderValue extends StatelessWidget {
  const OrderValue(this.name, this.value, {super.key, this.tone, this.icon});

  final String name;
  final String value;
  final Tone? tone;
  final LucideIcon? icon;

  @override
  Widget build(BuildContext context) {
    if (!context.largeText) return ValueRow(name, value, tone: tone, icon: icon);
    final colors = context.colors;
    final ink = tone?.of(colors).$2 ?? colors.ink;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          children: [
            Text(name, style: AppType.body.copyWith(color: colors.inkSoft)),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon case final icon?) ...[
                  AppIcon(icon, size: 16, stroke: 2.2, color: ink),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(value, style: AppType.bodyStrong.tabular.copyWith(color: ink)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

final _spaceInTime = RegExp(' (?=[AP]M|UTC)');

/// The rows of the moments of an order, with their exact times. On a narrow phone the time stands whole under its day.
List<Widget> momentRows(Iterable<OrderMoment> moments) => [for (final moment in moments) _MomentRow(moment)];

class _MomentRow extends StatelessWidget {
  const _MomentRow(this.moment);

  final OrderMoment moment;

  @override
  Widget build(BuildContext context) {
    final row = OrderValue(moment.title, formatDateTime(moment.at).replaceAll(_spaceInTime, '\u00a0'));
    final note = moment.note;
    if (note == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(note, style: AppType.small.copyWith(color: context.colors.inkFaint)),
        ),
      ],
    );
  }
}

/// The money of an order came back.
class ReturnedCard extends StatelessWidget {
  const ReturnedCard({required this.title, required this.text, super.key});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: colors.successSoft, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(14)),
              child: AppIcon(LucideIcons.arrowDownLeft, size: 22, stroke: 2.4, color: colors.success),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppType.total.tabular.copyWith(color: colors.success)),
                  Text(text, style: AppType.smallMedium.copyWith(color: colors.success)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A sentence under the cards of a page. Its last words lead to the support, and so does the whole of it.
class OrderNote extends StatelessWidget {
  const OrderNote(this.text, {required this.onSupport, super.key});

  static const _support = 'Contact support';

  /// The same words, which a line never parts.
  static const _together = 'Contact\u00a0support';

  final String text;
  final VoidCallback onSupport;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Some sentences of the shop already name the support.
    final [before, ...rest] = text.contains(_support) ? text.split(_support) : ['$text ', ''];
    return Pressable(
      onTap: onSupport,
      radius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: AppIcon(LucideIcons.info, size: 17, color: colors.inkFaint),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: before,
                  children: [
                    TextSpan(
                      text: _together,
                      semanticsLabel: _support,
                      style: AppType.smallStrong.copyWith(
                        color: colors.accentInk,
                        decoration: TextDecoration.underline,
                        decorationColor: colors.accentInk,
                      ),
                    ),
                    TextSpan(text: rest.join(_support)),
                  ],
                ),
                style: AppType.small.copyWith(color: colors.inkSoft),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The small tiles for what can be done with a finished order: beside each other, under each other when the text is large.
class OrderTiles extends StatelessWidget {
  const OrderTiles(this.tiles, {super.key});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final large = context.largeText;
    return IntrinsicHeight(
      child: Flex(
        direction: large ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, tile) in tiles.indexed) ...[
            if (index > 0) const SizedBox.square(dimension: 10),
            if (large) tile else Expanded(child: tile),
          ],
        ],
      ),
    );
  }
}

class OrderTile extends StatelessWidget {
  const OrderTile(this.icon, this.label, {required this.onTap, super.key, this.busy = false}) : isDone = false;

  /// What was asked for already: it only says so.
  const OrderTile.done(this.icon, this.label, {super.key}) : onTap = null, busy = false, isDone = true;

  final LucideIcon icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(18);
    final ink = isDone ? colors.success : colors.accentInk;
    final tile = Container(
      constraints: const BoxConstraints(minHeight: 78),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDone ? colors.successSoft : colors.surface,
        borderRadius: corners,
        boxShadow: isDone ? null : [BoxShadow(color: colors.line, spreadRadius: 1)],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) OrbitSpinner(size: 20, color: ink) else AppIcon(icon, size: 20, color: ink),
          const SizedBox(height: 7),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppType.captionStrong.copyWith(color: isDone ? ink : colors.ink),
          ),
        ],
      ),
    );
    if (isDone) return Semantics(container: true, liveRegion: true, child: tile);
    return Pressable(
      onTap: onTap,
      busy: busy,
      label: busy ? '$label, please wait' : null,
      radius: corners,
      child: tile,
    );
  }
}

/// The two ways on from an order that was not completed.
class RejectedButtons extends StatelessWidget {
  const RejectedButtons({required this.onServices, required this.onSupport, super.key});

  final VoidCallback onServices;
  final VoidCallback onSupport;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppButton('Choose another service', onTap: onServices),
      const SizedBox(height: 8),
      AppButton('Contact support', kind: ButtonKind.outline, height: 50, onTap: onSupport),
    ],
  );
}
