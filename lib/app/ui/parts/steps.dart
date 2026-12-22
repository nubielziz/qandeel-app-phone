import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

enum StepPhase {
  done('Done'),
  now('Current step'),
  next('Not yet');

  const StepPhase(this.spoken);

  /// What a screen reader says for the icon and the colour.
  final String spoken;
}

/// One line of the way an order goes, with its time or amount.
@immutable
final class OrderStep {
  const OrderStep(this.title, {required this.state, this.end});

  final String title;
  final String? end;
  final StepPhase state;
}

/// The way an order goes, from top to bottom. On the dark stage the step that runs now is gold.
class StepList extends StatelessWidget {
  const StepList(this.steps, {super.key, this.onStage = false});

  final List<OrderStep> steps;
  final bool onStage;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, step) in steps.indexed) _StepRow(step, last: index == steps.length - 1, onStage: onStage),
    ],
  );
}

class _StepRow extends StatelessWidget {
  const _StepRow(this.step, {required this.last, required this.onStage});

  final OrderStep step;
  final bool last;
  final bool onStage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = onStage ? 24.0 : 22.0;
    final (doneGround, doneInk) = onStage
        ? (const Color(0x29ffffff), AppColors.onStage)
        : (colors.successSoft, colors.success);
    final (nowGround, nowInk) = onStage ? (AppColors.gold, AppColors.onGold) : (colors.primary, AppColors.onPrimary);
    final rest = onStage ? const Color(0x4dffffff) : colors.lineStrong;
    final soft = onStage ? colors.stageInkSoft : colors.inkFaint;
    return Semantics(
      container: true,
      value: step.state.spoken,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                Between(
                  on: step.state != StepPhase.next,
                  builder: (context, reached, _) => Container(
                    width: size,
                    height: size,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (step.state == StepPhase.now ? nowGround : doneGround).withValues(
                        alpha: (step.state == StepPhase.now ? nowGround : doneGround).a * reached,
                      ),
                      border: Border.all(color: rest.withValues(alpha: rest.a * (1 - reached)), width: 2),
                    ),
                    child: step.state == StepPhase.next
                        ? null
                        : AppIcon(
                            step.state == StepPhase.now ? LucideIcons.zap : LucideIcons.check,
                            size: size - (step.state == StepPhase.now ? 10 : 9),
                            stroke: step.state == StepPhase.now ? 2.4 : 3,
                            color: step.state == StepPhase.now ? nowInk : doneInk,
                          ),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 2, constraints: const BoxConstraints(minHeight: 16), color: rest),
                  ),
              ],
            ),
            SizedBox(width: onStage ? 14 : 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 2 : (onStage ? 18 : 16)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        step.title,
                        style: AppType.bodyStrong.copyWith(color: step.state == StepPhase.next ? soft : null),
                      ),
                    ),
                    if (step.end case final end?) ...[
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(top: 1.5),
                        child: Text(
                          end,
                          style: AppType.small.tabular.copyWith(
                            color: onStage && step.state == StepPhase.now ? AppColors.gold : soft,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
