import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/take_back.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';

/// Reads the list below it again when it is pulled down. The pull moves the ball along the ring; letting go sends it into orbit.
class PullToRefresh extends StatefulWidget {
  const PullToRefresh({required this.onRefresh, required this.child, super.key, this.top = 0, this.color});

  final Future<void> Function() onRefresh;

  /// A vertical scroll view.
  final Widget child;

  /// Where the ring comes from under: the height of a bar that lies over the list.
  final double top;

  /// Other than gold, where the gold would be hard to see.
  final Color? color;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh> with TickerProviderStateMixin {
  static const _ring = 40.0;

  /// The pull that starts a refresh, and the place of the ring while it runs.
  static const _armed = 76.0;
  static const _open = 64.0;

  /// The finger moves further than the list: the pull feels elastic.
  static const _resistance = 0.5;

  late final AnimationController _pull = AnimationController.unbounded(vsync: this, value: 0)..addListener(_draw);
  late final AnimationController _around = AnimationController(vsync: this, duration: Motion.orbit)..addListener(_draw);
  final _value = ValueNotifier(const OrbitValue(0));

  bool _held = false;
  bool _busy = false;

  /// The refresh is over and the ring leaves, as it is.
  bool _leaves = false;

  /// What the ring showed when the finger let go; the orbit goes on from there.
  OrbitValue _start = const OrbitValue(0);

  /// How far the ring was from the arc of the pull when a finger caught it on its way out, and at which pull that was.
  ({double pull, double length, double turn})? _caught;

  /// The arc that belongs to the pull.
  double get _arc => (300 * _pull.value / _armed).clamp(0, 330);

  void _draw() {
    if (_leaves) {
      if (_pull.value <= 0) _leaves = false;
    } else if (_busy && !_around.isAnimating) {
      _value.value = const OrbitValue(OrbitSpinner.tail);
    } else if (_busy) {
      final grown = math.min(1, _around.lastElapsedDuration!.inMilliseconds / Motion.change.inMilliseconds);
      final length = _start.travelled;
      _value.value = OrbitValue(
        length + (OrbitSpinner.tail - length) * grown,
        turn: _start.turn - 360 * _around.value - (length - OrbitSpinner.tail) * grown,
      );
    } else {
      if (_pull.value <= 0) _caught = null;
      final (:pull, :length, :turn) = _caught ?? (pull: 0.0, length: 0.0, turn: 0.0);
      // The next part of the pull brings the ring back to it.
      final left = 1 - ((_pull.value - pull).abs() / _open).clamp(0.0, 1.0);
      _value.value = OrbitValue(_arc + length * left, turn: turn * left);
    }
  }

  void _catch() {
    if (!_leaves) return;
    _leaves = false;
    final OrbitValue(:travelled, :turn) = _value.value;
    // The shorter way around.
    _caught = (pull: _pull.value, length: travelled - _arc, turn: (turn + 180) % 360 - 180);
  }

  void _shrink(double by) => _pull.value = math.max(0, _pull.value - by * _resistance);

  bool _onScroll(ScrollNotification note) {
    if (note.depth != 0 || note.metrics.axis != Axis.vertical || _busy) return false;
    switch (note) {
      case OverscrollNotification(:final overscroll, dragDetails: _?) when overscroll < 0:
        _held = true;
        _catch();
        _pull.value = math.min(_pull.value - overscroll * _resistance, 1.5 * _armed);
      // The finger turns back: the pull goes first, as elastic as it came, and the list only after it.
      case ScrollUpdateNotification(:final scrollDelta?, dragDetails: _?) when _held && scrollDelta > 0:
        final back = math.min(scrollDelta, _pull.value / _resistance);
        _shrink(back);
        note.takeBack(back);
      // A list that has nowhere to go.
      case OverscrollNotification(:final overscroll, dragDetails: _?) when _held:
        _shrink(overscroll);
      case ScrollEndNotification() when _held:
        _letGo();
      // The finger is up and the list flies on.
      case ScrollUpdateNotification(dragDetails: null) when _held:
        _letGo();
      default:
    }
    return false;
  }

  void _letGo() {
    _held = false;
    if (_pull.value >= _armed) {
      unawaited(_refresh());
    } else {
      _settle(0);
    }
  }

  void _settle(double place) {
    if (context.stillMotion) {
      _pull.value = place;
    } else {
      _pull.springTo(place, Motion.settle);
    }
  }

  Future<void> _refresh() async {
    if (_busy) return;
    _start = _value.value;
    _around.value = 0;
    _busy = true;
    _leaves = false;
    _caught = null;
    if (!context.stillMotion) unawaited(_around.repeat().orCancel.catchError((_) {}));
    _settle(_open);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _busy = false;
        _leaves = true;
        _around.stop();
        _settle(0);
      }
    }
  }

  @override
  void dispose() {
    _pull.dispose();
    _around.dispose();
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    customSemanticsActions: {const CustomSemanticsAction(label: 'Refresh'): () => unawaited(_refresh())},
    child: NotificationListener<OverscrollIndicatorNotification>(
      // The list itself moves with the pull; Android's stretch stays for its lower end.
      onNotification: (note) {
        if (note.leading) note.disallowIndicator();
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          children: [
            Positioned(
              top: widget.top,
              left: 0,
              right: 0,
              child: AnimatedBuilder(
                animation: _pull,
                builder: (context, child) => Opacity(
                  opacity: (_pull.value / (_armed * 0.5)).clamp(0, 1),
                  child: Transform.translate(offset: Offset(0, _pull.value / 2 - _ring / 2), child: child),
                ),
                child: Center(
                  child: Orbit(
                    size: const Size.square(_ring),
                    value: _value,
                    track: context.colors.control,
                    color: widget.color ?? AppColors.gold,
                    waits: false,
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _pull,
              builder: (context, child) =>
                  Transform.translate(offset: Offset(0, math.max(0, _pull.value)), child: child),
              child: widget.child,
            ),
          ],
        ),
      ),
    ),
  );
}
