import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

/// Every duration, curve, spring and distance of the app's motion. A screen never writes its own.
abstract final class Motion {
  /// The answer to a finger.
  static const touch = Duration(milliseconds: 120);

  /// Something leaves; always shorter than it came.
  static const exit = Duration(milliseconds: 150);

  /// One tab fades into the next: the old one leaves in the first part of the time, the new one comes in the rest.
  static const tab = Duration(milliseconds: 200);
  static const tabOut = Interval(0, 0.35, curve: exitCurve);
  static const tabIn = Interval(0.35, 1, curve: enterCurve);

  /// The size a tab comes from.
  static const tabFrom = 0.98;

  /// A part changes its state or its colour, and the theme fades.
  static const change = Duration(milliseconds: 250);

  /// Something arrives.
  static const enter = Duration(milliseconds: 300);

  /// How long something that has just come takes no tap: the second one of a finger in a hurry was meant for what stood there
  /// before.
  static const calm = Duration(milliseconds: 500);

  /// The ring moves on, closes or draws itself.
  static const ring = Duration(milliseconds: 900);

  /// The Pay button shrinks to the ball of the ring.
  static const handover = Duration(milliseconds: 420);

  /// It shrinks first and then flies, so the eye keeps hold of it.
  static const handoverShrinks = Interval(0, 0.6, curve: enterCurve);
  static const handoverFlies = Interval(0.2, 1, curve: changeCurve);

  /// The gold light of a finished order rises and falls.
  static const swell = Duration(milliseconds: 700);

  /// Up fast, down slowly.
  static final swellCurve = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: enterCurve)), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0).chain(CurveTween(curve: loopCurve)), weight: 65),
  ]);

  /// The check of a finished order draws itself.
  static const draw = Duration(milliseconds: 350);

  /// The tick of a checkbox or a switch draws itself.
  static const tick = Duration(milliseconds: 200);

  /// The bell swings once.
  static const swing = Duration(milliseconds: 300);

  /// A mark grows and falls back when its number is news.
  static const pop = Duration(milliseconds: 300);

  /// A small picture tells its story once, for example a voice note that is heard.
  static const story = Duration(milliseconds: 1800);

  /// A wrong field moves aside and back.
  static const shake = Duration(milliseconds: 300);

  /// Digits turn to a new amount.
  static const roll = Duration(milliseconds: 300);

  // The loops: only while the app loads or waits.
  static const halo = Duration(milliseconds: 2400);
  static const breath = Duration(milliseconds: 1600);
  static const orbit = Duration(milliseconds: 1400);

  /// Skeletons and spinners wait this long, so a fast answer shows none.
  static const patience = Duration(milliseconds: 200);

  /// How long a notice stays.
  static const notice = Duration(seconds: 4);

  /// Between two cards that rise one after another, and how many of them do.
  static const step = Duration(milliseconds: 30);
  static const steps = 8;

  static const enterCurve = Curves.easeOutCubic;
  static const exitCurve = Curves.easeInCubic;

  /// [exitCurve] for an animation that runs backwards, which reads its curve from the end.
  static final Curve exitBackCurve = exitCurve.flipped;

  static const changeCurve = Curves.easeInOutCubic;
  static const ringCurve = Curves.easeOutCubic;
  static const loopCurve = Curves.easeInOut;

  /// How far things rise when they arrive.
  static const rise = 12.0;
  static const shakeBy = 6.0;

  /// How far the bell swings, in radians.
  static const swingBy = 0.32;

  /// How much a mark grows.
  static const popBy = 0.24;
  static const pressed = 0.97;

  /// Follows a finger that presses.
  static final press = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 220),
    bounce: 0.25,
  );

  /// A pill or a knob slides to its new place.
  static final slide = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 320),
    bounce: 0.18,
  );

  /// A sheet settles after the finger lets go. It never swings over its end.
  static final settle = SpringDescription.withDurationAndBounce(duration: const Duration(milliseconds: 380));

  /// A sheet leaves, quicker than it came.
  static final leave = SpringDescription.withDurationAndBounce(duration: const Duration(milliseconds: 260));
}

extension MotionOfContext on BuildContext {
  /// Whether the person turned animations off: changes are then shown at once or with a short fade, and nothing loops.
  bool get stillMotion => MediaQuery.disableAnimationsOf(this) || MediaQuery.reduceMotionOf(this);

  /// [duration], or no time at all when animations are off.
  Duration motion(Duration duration) => stillMotion ? Duration.zero : duration;
}

/// Runs an [AnimationController] with a spring from where it is, at the speed it has.
extension SpringTo on AnimationController {
  TickerFuture springTo(double target, SpringDescription spring, {double? velocity}) =>
      animateWith(SpringSimulation(spring, value, target, velocity ?? this.velocity, snapToEnd: true));
}
