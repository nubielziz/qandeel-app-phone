import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/calm.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/seen.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The first page for whoever is not signed in. An entry without its callback is left out.
class WelcomePage extends StatelessWidget {
  const WelcomePage({required this.onBrowse, super.key, this.onSignUp, this.onSignIn});

  final VoidCallback? onSignUp;
  final VoidCallback? onSignIn;
  final VoidCallback onBrowse;

  static const _phones = AssetImage('assets/images/welcome.jpg');
  static const _wordmark = AssetImage('assets/images/logo-wordmark-inverse.png');

  /// Decodes the pictures while the launch mark is on screen, so that the page fades in complete.
  static void prepare(BuildContext context) {
    unawaited(precacheImage(_phones, context));
    unawaited(precacheImage(_wordmark, context));
  }

  /// How much of the picture stays visible when large text needs the room.
  static const _least = 132.0;

  /// The height over which the picture sinks into the ground.
  static const _sink = 109.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Image(image: _wordmark, height: 20, semanticLabel: 'IMEI-HUB'),
        const SizedBox(height: 16),
        const Heading(Text('Premium IMEI checks and carrier unlocks', style: AppType.welcome)),
        const SizedBox(height: 10),
        Text(
          'Choose a service, pay securely and follow your order in your account.',
          style: AppType.body.copyWith(color: colors.welcomeInkSoft),
        ),
        const SizedBox(height: 22),
      ],
    );
    final ways = [
      if (onSignUp case final onSignUp?)
        AppButton('Create an account', onTap: onSignUp, kind: ButtonKind.stage, height: AppButton.tall),
      if (onSignIn case final onSignIn?)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: AppButton('Sign in', onTap: onSignIn, kind: ButtonKind.stageQuiet, height: AppButton.tall),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Center(
          child: LinkButton(
            'Browse services',
            onTap: onBrowse,
            icon: LucideIcons.arrowRight,
            iconSize: 17,
            style: AppType.bodyStrong,
            color: AppColors.onStage,
          ),
        ),
      ),
    ];
    return AppPage(
      color: colors.welcome,
      overDark: true,
      child: Stack(
        children: [
          const Positioned(top: 20, left: 0, right: 0, child: _Hero()),
          LayoutBuilder(
            builder: (context, room) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: room.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const SizedBox(height: _least),
                    // The picture sinks into the ground that carries the words, wherever they begin.
                    SizedBox(height: _sink, width: double.infinity, child: _Shade.half(colors.welcome, const [0, 1])),
                    ColoredBox(
                      color: colors.welcome,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 38, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            RiseIn(child: words),
                            NoticeFloor(
                              child: Padding(
                                padding: EdgeInsets.only(bottom: 10 + MediaQuery.viewPaddingOf(context).bottom),
                                child: Calm(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      for (final (index, way) in ways.indexed) RiseIn(order: 2 * index + 2, child: way),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The two phones with the ring around them. The ball draws it once, when the page is there.
class _Hero extends StatelessWidget {
  const _Hero();

  /// The picture's own size; the ring is placed in it.
  static const _picture = Size(900, 992);
  static const _ring = Offset(425, 520);
  static final Animatable<OrbitValue> _drawing = Animatable.fromCallback(
    (way) => OrbitValue(223 * Motion.ringCurve.transform(way)),
  );

  /// The darker, harder look of the dark theme.
  static const _dim = 0.3;
  static const _harder = 0.16;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // How dark the theme is, while one fades into the other.
    final night = colors.night;
    return LayoutBuilder(
      builder: (context, room) {
        // A little wider than the phone, as in the design; not larger than the picture itself on a tablet.
        final width = (room.maxWidth * 432 / 412).clamp(0.0, _picture.width);
        final scale = width / _picture.width;
        final size = _picture * scale;
        final shape = OrbitShape(centre: _ring * scale, radius: 385 * scale, tilt: -26, thickness: 0.61, ball: 0.517);
        final contrast = 1 + _harder * night;
        final light = 1 - _dim * night;
        final shift = 127.5 * (1 - contrast);
        return SizedBox(
          height: size.height,
          child: OverflowBox(
            maxWidth: size.width,
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColorFiltered(
                    colorFilter: ColorFilter.matrix([
                      for (var row = 0; row < 3; row++) ...[
                        for (var column = 0; column < 4; column++) row == column ? contrast * light : 0,
                        shift,
                      ],
                      0, 0, 0, 1, 0, //
                    ]),
                    child: const Image(
                      image: WelcomePage._phones,
                      fit: BoxFit.fill,
                      semanticLabel: 'Two phones with the golden ring of IMEI-HUB around them',
                    ),
                  ),
                  _Shade(colors.welcome, Alignment.topCenter, Alignment.bottomCenter, const [0, 70 / 476]),
                  _Shade.half(colors.welcome, const [354 / 476, 463 / 476]),
                  Opacity(
                    opacity: night,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Shade(colors.welcome, Alignment.centerLeft, Alignment.centerRight, const [0, 0.22]),
                        _Shade(colors.welcome, Alignment.centerRight, Alignment.centerLeft, const [0, 0.2]),
                      ],
                    ),
                  ),
                  PlayOnce(
                    // The page itself comes first.
                    wait: Motion.enter,
                    duration: Motion.ring,
                    builder: (context, way) {
                      final value = way.drive(_drawing);
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(painter: _RingShadow(shape, scale, value)),
                          Orbit(size: size, shape: shape, value: value, track: null, waits: false),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The page's colour over one edge of the picture.
class _Shade extends StatelessWidget {
  const _Shade(this.color, this.begin, this.end, this.stops) : _strengths = const [1, 0];

  /// Downwards, and only half of the way to the full shade: on a phone as tall as the design's, the picture's own lower shade lies
  /// exactly under the one of the ground, and both together are even.
  const _Shade.half(this.color, this.stops)
    : begin = Alignment.topCenter,
      end = Alignment.bottomCenter,
      _strengths = _halves;

  /// `1 - sqrt(1 - t)` at even steps of t.
  static const _halves = [0.0, 0.106, 0.225, 0.368, 0.553, 1.0];

  final Color color;
  final Alignment begin;
  final Alignment end;
  final List<double> stops;
  final List<double> _strengths;

  @override
  Widget build(BuildContext context) {
    final last = _strengths.length - 1;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: begin,
          end: end,
          colors: [for (final strength in _strengths) color.withValues(alpha: strength)],
          stops: [for (var i = 0; i <= last; i++) stops.first + (stops.last - stops.first) * i / last],
        ),
      ),
    );
  }
}

/// The shadow of the ring, where it passes over the front phone.
class _RingShadow extends CustomPainter {
  const _RingShadow(this.shape, this.scale, this.value) : super(repaint: value);

  static const _from = 211.0;
  static const _to = 697.0;
  static const _below = 21.0;

  final OrbitShape shape;
  final double scale;
  final Animation<OrbitValue> value;

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..clipRect(Rect.fromLTRB(_from * scale, 0, _to * scale, size.height))
    ..translate(0, _below * scale)
    ..drawPath(shape.band(value.value, OrbitHalf.front), Paint()..color = AppColors.ringShade);

  @override
  bool shouldRepaint(_RingShadow old) => old.shape != shape || old.scale != scale || old.value != value;
}
