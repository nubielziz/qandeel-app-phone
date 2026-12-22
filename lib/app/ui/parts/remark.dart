import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// What is wrong with the part above it, or a [note] while nothing is. It opens its own room, and one text fades into the other
/// while the room takes the height of the new one.
class Remark extends StatelessWidget {
  const Remark({required this.error, super.key, this.note, this.padding = EdgeInsets.zero});

  final String? error;
  final String? note;
  final EdgeInsets padding;

  /// The text that leaves takes no room and is no longer read out.
  static Widget _onlyNew(Widget? current, List<Widget> previous) => Stack(
    children: [
      for (final text in previous)
        Positioned(
          key: text.key,
          left: 0,
          right: 0,
          top: 0,
          child: ExcludeSemantics(child: text),
        ),
      ?current,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final error = this.error;
    final text = error ?? note;
    if (text == null) return const Opening(child: null);
    final words = Padding(
      key: ValueKey((text, error != null)),
      padding: padding,
      child: Semantics(
        liveRegion: error != null,
        child: Text(
          text,
          style: error == null
              ? AppType.small.copyWith(color: colors.inkFaint)
              : AppType.smallStrong.copyWith(color: colors.danger),
        ),
      ),
    );
    if (context.stillMotion) return Opening(child: words);
    return Opening(
      child: AnimatedSize(
        duration: Motion.change,
        curve: Motion.enterCurve,
        alignment: Alignment.topLeft,
        child: AnimatedSwitcher(
          duration: Motion.enter,
          reverseDuration: Motion.exit,
          layoutBuilder: _onlyNew,
          child: words,
        ),
      ),
    );
  }
}
