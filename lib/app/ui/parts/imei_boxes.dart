import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/pop_in.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The fifteen digits of an IMEI in their three parts: model, serial and check digit.
class ImeiBoxes extends StatelessWidget {
  const ImeiBoxes(this.imei, {super.key, this.arrives = false});

  /// Up to fifteen digits; boxes without a digit stay empty.
  final String imei;

  /// Whether the digits come into their boxes one after another, where a typed IMEI has just been completed.
  final bool arrives;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      label: 'IMEI ${imei.split('').join(' ')}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 8, child: _part(context, 'Model (TAC)', 0, 8, colors.sunken, colors.ink, colors.inkFaint)),
          const SizedBox(width: 6),
          Expanded(flex: 6, child: _part(context, 'Serial', 8, 6, colors.sunken, colors.ink, colors.inkFaint)),
          const SizedBox(width: 6),
          SizedBox(
            width: 38,
            child: _part(context, 'Check', 14, 1, colors.successSoft, colors.success, colors.success),
          ),
        ],
      ),
    );
  }

  Widget _part(BuildContext context, String name, int first, int count, Color ground, Color ink, Color nameInk) =>
      Column(
        children: [
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(13)),
            child: Row(
              children: [
                for (var i = first; i < first + count; i++)
                  Expanded(child: Center(child: i < imei.length ? _digit(context, i, ink) : const SizedBox.shrink())),
              ],
            ),
          ),
          const SizedBox(height: 5),
          // The boxes have one width on every phone, so their names stop growing before they are cut.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name,
              maxLines: 1,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
              style: AppType.tiny.copyWith(color: nameInk, fontWeight: FontWeight.w400),
            ),
          ),
        ],
      );

  Widget _digit(BuildContext context, int index, Color ink) => PopIn(
    play: arrives,
    // Two at a time, so that the last one is not long in coming.
    order: index ~/ 2,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        imei[index],
        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
        style: AppType.digit.tabular.copyWith(color: ink),
      ),
    ),
  );
}
