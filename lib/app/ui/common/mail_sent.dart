import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/emailed_link.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// Says that something was emailed: a stage with a ring around an envelope, where it went, and the way to the mail app.
class MailSentPage extends ConsumerWidget {
  const MailSentPage({
    required this.title,
    required this.before,
    required this.address,
    required this.after,
    required this.other,
    super.key,
    this.child,
  });

  final String title;

  /// The words around the address, which can be empty.
  final String before;
  final String address;
  final String after;

  /// The button under the one that opens the mail app.
  final Widget other;

  /// Stands under the stage.
  final Widget? child;

  static const _ring = 236.0;

  /// How much of the ring's box lies under what is above and below it.
  static const _over = 20.0;
  static const _under = 26.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    bottom: BottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton('Open your mail app', icon: LucideIcons.mail, onTap: () => unawaited(openMailApp(context, ref))),
          const SizedBox(height: 4),
          other,
        ],
      ),
    ),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(context),
          Padding(
            padding: const EdgeInsets.all(AppPage.side),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (child case final child?) ...[child, const SizedBox(height: 14)],
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: InfoLine('Check your spam folder if you do not see it.'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _head(BuildContext context) {
    final colors = context.colors;
    // A phone with little room gives it to the words.
    final scale = MediaQuery.sizeOf(context).height < 700 ? 0.66 : 1.0;
    final barEnd = MediaQuery.paddingOf(context).top + 56;
    return AnnotatedRegion(
      // The status bar has light signs only as long as the stage is under it.
      value: systemBars(context, overDark: true, ground: colors.stage),
      child: LayoutBuilder(
        builder: (context, room) => Stage(
          radius: Stage.headCorners,
          ringLight: RingLight(
            centre: Offset(room.maxWidth / 2, barEnd + (_ring / 2 - _over) * scale),
            radius: 170 * scale,
            strength: 0.15,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TopBar('', color: AppColors.onStage),
              SizedBox(
                height: (_ring - _over - _under) * scale,
                child: OverflowBox(
                  maxHeight: _ring * scale,
                  alignment: const Alignment(0, 2 * _over / (_over + _under) - 1),
                  child: _MailRing(scale: scale),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                child: Column(
                  children: [
                    Semantics(
                      header: true,
                      namesRoute: true,
                      child: Text(title, textAlign: TextAlign.center, style: AppType.stageTitle),
                    ),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        text: before,
                        children: [
                          TextSpan(
                            text: address,
                            style: const TextStyle(color: AppColors.onStage, fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: after),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: AppType.body.copyWith(color: colors.stageInkSoft),
                    ),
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

/// The ring as far as something that was sent, around an envelope. It draws itself once the page has arrived.
class _MailRing extends StatefulWidget {
  const _MailRing({required this.scale});

  final double scale;

  @override
  State<_MailRing> createState() => _MailRingState();
}

class _MailRingState extends State<_MailRing> with SingleTickerProviderStateMixin {
  late final AnimationController _travel = AnimationController(vsync: this, duration: Motion.ring);
  late final Animation<OrbitValue> _value = _travel.drive(
    Animatable.fromCallback((t) => OrbitValue(OrbitStage.paid.travelled * Motion.ringCurve.transform(t))),
  );
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      _route?.animation?.removeStatusListener(_draw);
      _route = route?..animation?.addStatusListener(_draw);
    }
    context.stillMotion ? _travel.value = 1 : _draw(route?.animation?.status ?? AnimationStatus.completed);
  }

  void _draw(AnimationStatus arrival) {
    // A page is built once out of sight first, and counts as arrived then.
    if (arrival.isCompleted && !(_route?.offstage ?? false) && _travel.isDismissed) _travel.forward();
  }

  @override
  void dispose() {
    _route?.animation?.removeStatusListener(_draw);
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = MailSentPage._ring * widget.scale;
    final corners = BorderRadius.circular(27 * widget.scale);
    // How dark the theme is, while one fades into the other: a dark plate shines at its edges.
    final night = colors.stageEdge.a / AppColors.dark.stageEdge.a;
    return ExcludeSemantics(
      child: Orbit(
        size: Size.square(size),
        shape: OrbitShape.box(size, ball: 0.856),
        value: _value,
        child: Container(
          width: 92 * widget.scale,
          height: 92 * widget.scale,
          decoration: BoxDecoration(
            borderRadius: corners,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [colors.outline, colors.surface],
            ),
            boxShadow: [BoxShadow(color: AppColors.onStage.withValues(alpha: 0.07 * night), spreadRadius: 1)],
          ),
          child: CustomPaint(
            foregroundPainter: TopLight(corners, AppColors.onStage.withValues(alpha: 0.16 * night)),
            child: Center(
              child: AppIcon(LucideIcons.mail, size: 42 * widget.scale, stroke: 1.8, color: colors.ink),
            ),
          ),
        ),
      ),
    );
  }
}
