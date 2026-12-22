import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_draft.dart';

/// The large amount while it is typed. A new digit rises into its place while the others make room.
///
/// Digits that are typed stand under each other from the left, so this is no `RollingText`, which counts to another amount.
class TypedAmount extends StatelessWidget {
  const TypedAmount(this.draft, {required this.style, super.key});

  final FundsDraft draft;
  final TextStyle style;

  /// It is large already: it grows less than the other text.
  static const _mostScale = 1.3;

  static double heightOf(BuildContext context, TextStyle style) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _mostScale).scale(style.fontSize!) * style.height!;

  @override
  Widget build(BuildContext context) {
    final [whole, ...rest] = draft.typed.split('.');
    final digits = whole.isEmpty ? '0' : whole;
    final decimals = rest.firstOrNull;

    /// Whether a comma follows the digit at this place.
    bool groupEnds(int place) => place < digits.length - 1 && (digits.length - 1 - place) % 3 == 0;

    String at(String signs, int place) => place < signs.length ? signs[place] : '';

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Amount, ${draft.shown}',
      excludeSemantics: true,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: _mostScale,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: DefaultTextStyle.merge(
            style: style.tabular,
            maxLines: 1,
            softWrap: false,
            child: context.stillMotion
                ? Text(draft.shown)
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(r'$'),
                      for (var place = 0; place < FundsDraft.maxWhole; place++) ...[
                        _Sign(at(digits, place)),
                        _Sign(groupEnds(place) ? ',' : ''),
                      ],
                      _Sign(decimals == null ? '' : '.'),
                      for (var place = 0; place < FundsDraft.maxDecimals; place++) _Sign(at(decimals ?? '', place)),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// The place of one sign; empty it takes no room.
class _Sign extends StatelessWidget {
  const _Sign(this.sign);

  final String sign;

  static Widget _rise(Widget child, Animation<double> shown) => FadeTransition(
    opacity: shown,
    child: AnimatedBuilder(
      animation: shown,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, Motion.rise * (1 - shown.value)), child: child),
      child: child,
    ),
  );

  /// The sign that leaves takes no room.
  static Widget _onlyNew(Widget? current, List<Widget> previous) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final sign in previous) Positioned(key: sign.key, left: 0, top: 0, child: sign),
      ?current,
    ],
  );

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: Motion.touch,
    curve: Motion.enterCurve,
    alignment: Alignment.centerLeft,
    clipBehavior: Clip.none,
    child: AnimatedSwitcher(
      duration: Motion.tick,
      reverseDuration: Motion.touch,
      switchInCurve: Motion.enterCurve,
      switchOutCurve: Motion.exitBackCurve,
      transitionBuilder: _rise,
      layoutBuilder: _onlyNew,
      child: Text(sign, key: ValueKey(sign)),
    ),
  );
}
