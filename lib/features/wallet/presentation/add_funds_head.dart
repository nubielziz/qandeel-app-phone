import 'dart:math' as math;

import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_amount.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_draft.dart';

/// The dark head of the form: the amount, its limits and the round amounts.
///
/// Where the page is longer than the phone, the head closes from below while it scrolls: whoever types always sees the amount.
class AddFundsHead extends StatelessWidget {
  const AddFundsHead({
    required this.draft,
    required this.onQuick,
    required this.error,
    required this.attempt,
    super.key,
    this.waiting = false,
  });

  /// Whether the phone has too little height for the measures of the design.
  static bool isShort(BuildContext context) => MediaQuery.sizeOf(context).height < 700;

  /// What stays of the head when it is closed: the bar and the amount.
  static double lowHeight(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      math.max(56, context.lineOf(AppType.heading)) +
      _above(context) +
      TypedAmount.heightOf(context, _style(context)) +
      14;

  static double _above(BuildContext context) => isShort(context) ? 0 : 8;

  static TextStyle _style(BuildContext context) => isShort(context) ? AppType.amountSmall : AppType.amount;

  final FundsDraft draft;
  final ValueChanged<Money> onQuick;

  /// Why the amount was refused.
  final String? error;

  /// Counts the tries to send, so that the same refusal shakes again.
  final int attempt;

  /// The limits are still being read.
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final short = isShort(context);
    final quick = waiting ? const <Money?>[null, null, null, null] : draft.quickAmounts;
    final amount = draft.amount;
    return AnnotatedRegion(
      value: systemBars(context, overDark: true, ground: colors.page),
      child: Stage(
        radius: Stage.headCorners,
        // What has no room is cut off below; the stage itself always ends in its round corners.
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          fit: OverflowBoxFit.deferToChild,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TopBar('Add funds', close: true, color: AppColors.onStage),
              Padding(
                padding: EdgeInsets.fromLTRB(AppPage.side, _above(context), AppPage.side, short ? 16 : 20),
                child: Column(
                  children: [
                    Shake(
                      signal: error == null ? null : (error, attempt),
                      child: TypedAmount(draft, style: _style(context)),
                    ),
                    const SizedBox(height: 6),
                    _Limits(waiting ? null : draft),
                    Opening(
                      child: error == null
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  error!,
                                  textAlign: TextAlign.center,
                                  style: AppType.smallStrong.copyWith(color: AppColors.dark.danger),
                                ),
                              ),
                            ),
                    ),
                    if (quick.isNotEmpty) ...[
                      SizedBox(height: short ? 12 : 16),
                      Row(
                        children: [
                          for (final (index, offered) in quick.indexed) ...[
                            if (index > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _QuickAmount(
                                offered,
                                chosen: offered != null && offered == amount,
                                onTap: offered == null ? null : () => onQuick(offered),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Min $5.00 · Max $500.00", in red once the amount leaves them.
class _Limits extends ConsumerWidget {
  const _Limits(this.draft);

  /// Null while the limits are being read: the line only keeps its place.
  final FundsDraft? draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final draft = this.draft;
    final limits = draft?.limits;
    final words = [
      if (limits?.min case final min?) 'Min ${moneyText(ref, min)}',
      if (limits?.max case final max?) 'Max ${moneyText(ref, max)}',
    ].join(' · ');
    return Between(
      on: draft != null && draft.typed.isNotEmpty && !draft.isInRange,
      builder: (context, out, _) => Text(
        draft == null
            ? ''
            : words.isEmpty
            ? 'In US dollars'
            : words,
        textAlign: TextAlign.center,
        style: AppType.smallMedium.tabular.copyWith(color: Color.lerp(colors.stageInkSoft, AppColors.dark.danger, out)),
      ),
    );
  }
}

/// One round amount; an empty pill while the limits are being read.
class _QuickAmount extends StatelessWidget {
  const _QuickAmount(this.amount, {required this.chosen, required this.onTap});

  final Money? amount;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final amount = this.amount;
    final pill = Between(
      on: chosen,
      builder: (context, on, _) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Color.lerp(AppColors.stageQuiet, context.colors.plate, on),
          borderRadius: BorderRadius.circular(24),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            amount == null ? '' : FundsDraft.short(amount),
            style: AppType.buttonSmall.copyWith(color: Color.lerp(AppColors.onStage, AppColors.light.ink, on)),
          ),
        ),
      ),
    );
    if (amount == null) return ExcludeSemantics(child: pill);
    return Pressable(onTap: onTap, selected: chosen, radius: BorderRadius.circular(24), child: pill);
  }
}
