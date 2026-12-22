import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/orders/domain/order_result.dart';
import 'package:imei_hub/features/orders/presentation/order_parts.dart';
import 'package:imei_hub/features/orders/presentation/order_result_lines.dart';

/// What an order delivered: codes to copy one by one, the lines of a report, or a text.
class OrderResultCard extends StatefulWidget {
  const OrderResultCard(this.result, {required this.commentTitle, super.key, this.file});

  /// More codes than this open with a tap, so that what stands under them stays near.
  static const _shownCodes = 10;

  final OrderResult result;
  final String commentTitle;

  /// The button of the result file.
  final Widget? file;

  @override
  State<OrderResultCard> createState() => _OrderResultCardState();
}

class _OrderResultCardState extends State<OrderResultCard> {
  bool _showsAll = false;

  @override
  Widget build(BuildContext context) {
    final OrderResult(:code, :comment) = widget.result;
    final text = code?.trim() ?? '';
    final codes = widget.result.codes;
    final note = comment?.trim() ?? '';
    final shown = codes == null || _showsAll ? codes : codes.take(OrderResultCard._shownCodes).toList();
    return OrderCard(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      head: _Head(
        codes == null ? 'Result' : 'Your codes',
        copy: text.isEmpty
            ? null
            : codes == null
            ? _CopyButton(text, label: 'Copy')
            : _CopyButton(codes.join('\n'), label: 'Copy all'),
      ),
      rows: [
        if (shown != null)
          for (final (index, code) in shown.indexed) _CodeRow(code, number: index + 1)
        else if (text.isNotEmpty)
          ...switch (resultLines(text)) {
            final lines? => [for (final line in lines) _LineRow(line)],
            null => [_Words(text)],
          },
        if (codes != null && shown!.length < codes.length)
          LinkButton('Show all ${codes.length} codes', onTap: () => setState(() => _showsAll = true)),
        if (note.isNotEmpty) _Words(note, title: widget.commentTitle),
        ?widget.file,
        if (text.isEmpty && note.isEmpty && widget.file == null) const _Words('This order has no result to show.'),
      ],
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.title, {required this.copy});

  final String title;
  final Widget? copy;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(
      children: [
        Expanded(child: Heading(Text(title, style: AppType.heading))),
        if (copy case final copy?) ...[const SizedBox(width: 12), copy],
      ],
    ),
  );
}

/// Copies the whole result and says so in its own place for a while.
class _CopyButton extends ConsumerStatefulWidget {
  const _CopyButton(this.text, {required this.label});

  final String text;
  final String label;

  @override
  ConsumerState<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends ConsumerState<_CopyButton> {
  Timer? _end;

  Future<void> _copy() async {
    await ref.read(phoneProvider).copySecret(widget.text);
    if (!mounted) return;
    _end?.cancel();
    setState(() => _end = Timer(Motion.notice, () => setState(() => _end = null)));
  }

  @override
  void dispose() {
    _end?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
    // Only a node with words of its own is read out, so the button itself is live, and only while it has something to say.
    child: Semantics(
      liveRegion: _end != null,
      child: _end == null
          ? SoftButton(widget.label, icon: LucideIcons.copy, compact: true, onTap: _copy)
          : SoftButton('Copied', icon: LucideIcons.check, compact: true, onTap: _copy),
    ),
  );
}

class _CodeRow extends ConsumerWidget {
  const _CodeRow(this.code, {required this.number});

  final String code;
  final int number;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(code, style: AppType.bodyStrong.tabular),
        ),
      ),
      AppIconButton(
        LucideIcons.copy,
        label: 'Copy code $number',
        size: 19,
        color: context.colors.accentInk,
        onTap: () => copyText(context, ref, code, done: 'Code $number copied', secret: true),
      ),
    ],
  );
}

class _LineRow extends StatelessWidget {
  const _LineRow(this.line);

  final ResultLine line;

  @override
  Widget build(BuildContext context) => switch (line.name) {
    final name? when saysUnlocked(line) => ValueRow(
      name,
      line.value,
      tone: Tone.success,
      icon: LucideIcons.circleCheck,
    ),
    final name? => ValueRow(name, line.value),
    null => _Words(line.value),
  };
}

/// Words over the whole width, as they were written.
class _Words extends StatelessWidget {
  const _Words(this.text, {this.title});

  final String text;
  final String? title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title case final title?) ...[
          Text(title, style: AppType.smallStrong.copyWith(color: context.colors.inkFaint)),
          const SizedBox(height: 2),
        ],
        Text(text),
      ],
    ),
  );
}
