import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The fifteen digits of an IMEI in their three parts: model, serial and check digit.
///
/// With [lands], the digits fall into their boxes from left to right, as after a scan.
class ImeiBoxes extends StatefulWidget {
  const ImeiBoxes(this.imei, {super.key, this.lands = false});

  static const length = 15;

  /// Up to fifteen digits; boxes without a digit stay empty.
  final String imei;
  final bool lands;

  @override
  State<ImeiBoxes> createState() => _ImeiBoxesState();
}

class _ImeiBoxesState extends State<ImeiBoxes> with SingleTickerProviderStateMixin {
  static final _whole = Motion.digitStep * (ImeiBoxes.length - 1) + Motion.enter;

  late final AnimationController _landing = AnimationController(
    vsync: this,
    duration: _whole,
    value: widget.lands ? 0 : 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_landing.isCompleted) return;
    context.stillMotion ? _landing.value = 1 : _landing.forward();
  }

  @override
  void didUpdateWidget(ImeiBoxes old) {
    super.didUpdateWidget(old);
    if (widget.lands && old.imei != widget.imei && !context.stillMotion) _landing.forward(from: 0);
  }

  @override
  void dispose() {
    _landing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      label: 'IMEI ${widget.imei.split('').join(' ')}',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 8, child: _part('Model (TAC)', 0, 8, colors.sunken, colors.ink, colors.inkFaint)),
          const SizedBox(width: 6),
          Expanded(flex: 6, child: _part('Serial', 8, 6, colors.sunken, colors.ink, colors.inkFaint)),
          const SizedBox(width: 6),
          SizedBox(width: 38, child: _part('Check', 14, 1, colors.successSoft, colors.success, colors.success)),
        ],
      ),
    );
  }

  Widget _part(String name, int first, int count, Color ground, Color ink, Color nameInk) => Column(
    children: [
      Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(13)),
        child: Row(
          children: [
            for (var i = first; i < first + count; i++)
              Expanded(child: Center(child: i < widget.imei.length ? _digit(i, ink) : const SizedBox.shrink())),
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

  Widget _digit(int index, Color ink) {
    final begin = (Motion.digitStep * index).inMicroseconds / _whole.inMicroseconds;
    final end = begin + Motion.enter.inMicroseconds / _whole.inMicroseconds;
    final way = Interval(begin, end.clamp(0, 1), curve: Motion.enterCurve);
    return AnimatedBuilder(
      animation: _landing,
      builder: (context, child) {
        final t = way.transform(_landing.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, -Motion.rise * (1 - t)), child: child),
        );
      },
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          widget.imei[index],
          textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
          style: AppType.digit.tabular.copyWith(color: ink),
        ),
      ),
    );
  }
}
