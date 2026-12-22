import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';

/// Why a form as a whole was refused. It opens over the button and stays there until the next try, so it can be read again.
class Refusal extends StatefulWidget {
  const Refusal(this.sentence, {super.key, this.reference, this.action, this.padding = EdgeInsets.zero});

  /// The sentence of a failed call; null shows nothing.
  Refusal.of(Failure? failure, {super.key, this.action, this.padding = EdgeInsets.zero})
    : sentence = failure == null ? null : failureText(failure),
      reference = failure == null ? null : failureReference(failure);

  final String? sentence;

  /// The small print for the support.
  final String? reference;

  /// What helps: a button that leads to the wallet, or a word on what to look at first.
  final Widget? action;

  /// Only there while there is something to say.
  final EdgeInsets padding;

  @override
  State<Refusal> createState() => _RefusalState();
}

class _RefusalState extends State<Refusal> {
  @override
  void didUpdateWidget(Refusal old) {
    super.didUpdateWidget(old);
    if (widget.sentence != null && widget.sentence != old.sentence) Haptics.refusal();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sentence = widget.sentence;
    return Opening(
      child: sentence == null
          ? null
          : Padding(
              padding: widget.padding,
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: colors.dangerSoft, borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: AppIcon(LucideIcons.circleAlert, size: 18, color: colors.danger),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(sentence, style: AppType.smallStrong.copyWith(color: colors.danger)),
                            if (widget.reference case final reference?) ...[
                              const SizedBox(height: 3),
                              Text(reference, style: AppType.caption.copyWith(color: colors.inkSoft)),
                            ],
                            ?widget.action,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
