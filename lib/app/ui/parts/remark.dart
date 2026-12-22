import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// What is wrong with the part above it, or a [note] while nothing is. It opens its own room, and one text fades into the other.
class Remark extends StatelessWidget {
  const Remark({required this.error, super.key, this.note, this.padding = EdgeInsets.zero});

  final String? error;
  final String? note;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final error = this.error;
    final text = error ?? note;
    return Opening(
      child: text == null
          ? null
          : AnimatedSwitcher(
              duration: context.motion(Motion.enter),
              reverseDuration: context.motion(Motion.exit),
              layoutBuilder: (current, previous) => Stack(children: [...previous, ?current]),
              child: Padding(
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
              ),
            ),
    );
  }
}
