import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

enum StepPhase {
  done('Done'),
  now('Current step'),
  next('Not yet'),

  /// The way ended here without a result.
  refused('Refused');

  const StepPhase(this.spoken);

  /// What a screen reader says for the icon and the colour.
  final String spoken;
}

/// One line of the way an order goes, with its time or amount. Where there is no room beside the title, [end] stands under it. A
/// [note] says more in a line of its own.
@immutable
final class OrderStep {
  const OrderStep(this.title, {required this.state, this.end, this.note});

  final String title;
  final String? end;
  final String? note;
  final StepPhase state;
}

/// The way an order goes, from top to bottom. On the dark stage the step that runs now is gold and a refusal red. The lines
/// between the steps fill down to the last one that was reached, one after another when the list is first seen. No line fills
/// into a refusal.
class StepList extends StatelessWidget {
  const StepList(this.steps, {super.key, this.onStage = false, this.play = true, this.wait = Duration.zero});

  final List<OrderStep> steps;
  final bool onStage;

  /// False as long as something else has to happen before the lines fill.
  final bool play;

  /// How long the lines wait then, for a list that still arrives.
  final Duration wait;

  @override
  Widget build(BuildContext context) => PlayOnce(
    duration: Motion.ring,
    wait: wait,
    play: play,
    builder: (context, way) => Column(
      children: [
        for (final (index, step) in steps.indexed)
          _StepRow(
            step,
            // The part of the way in which the line of this step fills.
            way: way.drive(CurveTween(curve: Interval(index / steps.length, (index + 1) / steps.length))),
            next: index == steps.length - 1 ? null : steps[index + 1].state,
            onStage: onStage,
          ),
      ],
    ),
  );
}

class _StepRow extends StatelessWidget {
  const _StepRow(this.step, {required this.way, required this.next, required this.onStage});

  final OrderStep step;
  final Animation<double> way;

  /// The step the line leads to; null at the end of the list.
  final StepPhase? next;
  final bool onStage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = onStage ? 24.0 : 22.0;
    final rest = onStage ? AppColors.stageStepRest : colors.lineStrong;
    final soft = onStage ? colors.stageInkSoft : colors.inkFaint;
    final (ground, icon) = switch (step.state) {
      StepPhase.done => (
        onStage ? AppColors.stageStep : colors.successSoft,
        AppIcon(LucideIcons.check, size: size - 9, stroke: 3, color: onStage ? AppColors.onStage : colors.success),
      ),
      StepPhase.now => (
        onStage ? AppColors.gold : colors.primary,
        AppIcon(LucideIcons.zap, size: size - 10, stroke: 2.4, color: onStage ? AppColors.onGold : AppColors.onPrimary),
      ),
      StepPhase.refused => (
        onStage ? AppColors.markRefused : colors.dangerSoft,
        AppIcon(LucideIcons.x, size: size - 9, stroke: 3, color: onStage ? AppColors.onStage : colors.danger),
      ),
      StepPhase.next => (rest, null),
    };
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
                      color: ground.withValues(alpha: ground.a * reached),
                      border: Border.all(color: rest.withValues(alpha: rest.a * (1 - reached)), width: 2),
                    ),
                    child: icon,
                  ),
                ),
                if (next case final next?)
                  Expanded(
                    child: Between(
                      on: next != StepPhase.next && next != StepPhase.refused,
                      builder: (context, reached, _) => CustomPaint(
                        painter: _LinePainter(
                          way,
                          reached,
                          rest: rest,
                          color: onStage ? AppColors.gold : colors.success,
                        ),
                        child: const SizedBox(width: 2, height: 16),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(width: onStage ? 14 : 12),
            Expanded(
              child: Padding(
                // The first line stands at the middle of the circle.
                padding: EdgeInsets.only(top: onStage ? 1 : 0, bottom: next == null ? 2 : (onStage ? 19 : 16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Text(
                          step.title,
                          style: AppType.bodyStrong.copyWith(color: step.state == StepPhase.next ? soft : null),
                        ),
                        if (step.end case final end?)
                          Text(
                            end,
                            style: AppType.small.tabular.copyWith(
                              color: onStage && step.state == StepPhase.now ? AppColors.gold : soft,
                            ),
                          ),
                      ],
                    ),
                    if (step.note case final note?) Text(note, style: AppType.small.copyWith(color: soft)),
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

/// The line to the next step, filled from its top as far as the way of the list and the news of the next step allow.
class _LinePainter extends CustomPainter {
  const _LinePainter(this.way, this.reached, {required this.rest, required this.color}) : super(repaint: way);

  final Animation<double> way;
  final double reached;
  final Color rest;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = rest);
    final filled = way.value * reached;
    if (filled > 0) canvas.drawRect(Offset.zero & Size(size.width, size.height * filled), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.way != way || old.reached != reached || old.rest != rest || old.color != color;
}
