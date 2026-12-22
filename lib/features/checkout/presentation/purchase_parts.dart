import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';

/// The picture of a service for a plate. A logo keeps a wide margin, as in the design of the order pages.
class ServicePicture extends StatelessWidget {
  const ServicePicture(this.art, {required this.width, super.key});

  static const _logoShare = 0.76;

  final ServiceArt art;
  final double width;

  @override
  Widget build(BuildContext context) => art.fills
      ? art.picture(width: width)
      : FractionallySizedBox(
          widthFactor: _logoShare,
          heightFactor: _logoShare,
          child: art.picture(width: width),
        );
}

/// The service that is bought: its picture, its name and one line about it.
class ServiceHead extends StatelessWidget {
  const ServiceHead({required this.art, required this.name, super.key, this.note = ''});

  ServiceHead.of(Service service, {super.key}) : art = service.art, name = service.title, note = service.category.name;

  final ServiceArt art;
  final String name;

  /// Empty shows nothing.
  final String note;

  static const _size = 52.0;

  @override
  Widget build(BuildContext context) {
    final large = context.largeText;
    final picture = Plate(
      size: _size,
      line: true,
      fills: art.fills,
      child: ServicePicture(art, width: _size),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          name,
          maxLines: large ? null : 3,
          overflow: large ? null : TextOverflow.ellipsis,
          style: AppType.bodyStrong.copyWith(height: 20 / 15),
        ),
        if (note.isNotEmpty) Text(note, style: AppType.small.copyWith(color: context.colors.inkFaint)),
      ],
    );
    // Beside a large text the picture would leave no room for the name.
    if (large) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [picture, words]);
    }
    return Row(
      children: [
        picture,
        const SizedBox(width: 12),
        Expanded(child: words),
      ],
    );
  }
}

/// The shape of a [ServiceHead].
class ServiceHeadBones extends StatelessWidget {
  const ServiceHeadBones({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    children: [
      Bone(width: ServiceHead._size, height: ServiceHead._size, radius: 15),
      SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Bone(height: 12),
            SizedBox(height: 10),
            FractionallySizedBox(widthFactor: 0.5, child: Bone(height: 10)),
          ],
        ),
      ),
    ],
  );
}

/// How far a purchase is: two bars under the title, the second one for its review.
class StepBar extends StatelessWidget {
  const StepBar({super.key, this.review = false});

  final bool review;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget bar(Color color) => Expanded(
      child: Container(
        height: 4,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
    );
    return Semantics(
      container: true,
      liveRegion: true,
      label: review ? 'Step 2 of 2' : 'Step 1 of 2',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 0),
        child: Between(
          on: review,
          builder: (context, reached, _) => Row(
            spacing: 6,
            children: [bar(colors.primary), bar(Color.lerp(colors.lineStrong, colors.primary, reached)!)],
          ),
        ),
      ),
    );
  }
}

/// Shows [text] in [box] when it is not what was typed there, for example after a sign-out.
void mirrorText(TextEditingController box, String text) {
  if (box.text == text) return;
  box.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
}

/// How many units are bought: one of the packs, or a number that is typed or changed by one with the buttons beside it.
class QuantityBox extends StatefulWidget {
  const QuantityBox({
    required this.rule,
    required this.value,
    required this.error,
    required this.attempt,
    required this.onChanged,
    super.key,
    this.focus,
  });

  final QuantityRule rule;
  final String value;
  final String? error;
  final int attempt;
  final ValueChanged<String> onChanged;

  /// For a form that gives the focus to its boxes itself.
  final FocusNode? focus;

  @override
  State<QuantityBox> createState() => _QuantityBoxState();
}

class _QuantityBoxState extends State<QuantityBox> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(QuantityBox old) {
    super.didUpdateWidget(old);
    mirrorText(_text, widget.value);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _choose(List<int> packs) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet(
      context,
      title: 'Quantity',
      choices: [for (final pack in packs) (value: pack, label: formatNumber(pack))],
      chosen: widget.rule.parse(widget.value),
    );
    if (chosen != null && mounted) widget.onChanged('$chosen');
  }

  @override
  Widget build(BuildContext context) {
    final QuantityBox(:rule, :error, :attempt, :onChanged) = widget;
    // Null for a number outside the rule, which goes back into it with the first tap.
    final now = rule.parse(widget.value);
    if (rule.mode case PackQuantity(:final options)) {
      return ChoiceField(
        label: 'Quantity',
        hint: 'Choose a quantity',
        value: now == null ? null : formatNumber(now),
        error: error,
        attempt: attempt,
        onTap: () => unawaited(_choose(options)),
      );
    }
    VoidCallback? step(int by) {
      final next = now == null ? rule.defaultQuantity : now + by;
      return rule.allows(next) ? () => onChanged('$next') : null;
    }

    return AppField(
      label: 'Quantity',
      controller: _text,
      focus: widget.focus,
      note: rule.ruleText,
      error: error,
      attempt: attempt,
      keyboard: TextInputType.number,
      action: TextInputAction.next,
      // The largest quantity the shop takes has six digits.
      formatters: [LengthLimitingTextInputFormatter(6)],
      style: AppType.input.tabular,
      onChanged: onChanged,
      end: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIconButton(LucideIcons.minus, label: 'One less', onTap: step(-1)),
          AppIconButton(LucideIcons.plus, label: 'One more', onTap: step(1)),
        ],
      ),
    );
  }
}
