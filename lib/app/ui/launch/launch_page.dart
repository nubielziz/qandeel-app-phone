import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/launch/launch_mark.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';

/// Takes over the system's splash screen without a jump and draws the ring once around the logo.
///
/// While the session is still being read, the ball keeps going around. [onDrawn] says that the first round is over.
class LaunchPage extends StatefulWidget {
  const LaunchPage({required this.onDrawn, super.key});

  final VoidCallback onDrawn;

  @override
  State<LaunchPage> createState() => _LaunchPageState();
}

class _LaunchPageState extends State<LaunchPage> with SingleTickerProviderStateMixin {
  late final AnimationController _round = AnimationController(vsync: this, duration: Motion.ring);
  late final CurvedAnimation _way = CurvedAnimation(parent: _round, curve: Motion.changeCurve);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (context.stillMotion) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _drawn());
      return;
    }
    // The first frame is the still mark, as the system drew it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _round.forward().whenComplete(_drawn);
    });
  }

  void _drawn() {
    if (!mounted) return;
    widget.onDrawn();
    if (!context.stillMotion) _round.repeat(period: Motion.orbit);
  }

  @override
  void dispose() {
    _way.dispose();
    _round.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: systemBars(context, overDark: true, ground: AppColors.launch),
    child: ColoredBox(
      color: AppColors.launch,
      child: Center(child: LaunchMark(way: _way)),
    ),
  );
}
