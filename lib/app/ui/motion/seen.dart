import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Follows whether a part is in sight, through all the lists around it: a row that scrolls sideways may itself be scrolled out of
/// sight.
mixin SightState<T extends StatefulWidget> on State<T> {
  /// The lists around the part, the nearest first.
  List<ScrollableState> _lists = const [];
  bool _inSight = true;

  /// False from the moment on in which no more of the part is seen than [enough] asks for.
  bool get inSight => _inSight;

  /// Whether the place of the part was looked at, which needs a frame when it stands in a list.
  bool get isPlaced => _placed || _lists.isEmpty;
  bool _placed = false;

  /// How much of the height must be seen, from 0 for any of it to 1 for all of it.
  double get enough => 0;

  /// How much at the lower edge of the screen something floating covers, which is not seen.
  double get covered => 0;

  /// Runs when [inSight] or [isPlaced] changed.
  void onSight();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final looks = _lists.isNotEmpty;
    _lists = [
      for (
        var list = Scrollable.maybeOf(context);
        list != null;
        list = list.context.findAncestorStateOfType<ScrollableState>()
      )
        list,
    ];
    if (!looks && _lists.isNotEmpty) _lookAfterFrame();
  }

  /// Looks after every frame that is drawn anyway: a part also comes into sight when something above it closes, not only by
  /// scrolling. This asks for no frame of its own.
  void _lookAfterFrame() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _lists.isEmpty) return;
    _look();
    _lookAfterFrame();
  });

  void _look() {
    final seen = _lists.every(_isIn);
    if (seen == _inSight && _placed) return;
    _placed = true;
    _inSight = seen;
    onSight();
  }

  /// Whether enough of the part is inside the window of [list].
  bool _isIn(ScrollableState list) {
    final box = context.findRenderObject();
    final view = list.mounted ? list.notificationContext?.findRenderObject() : null;
    if (box is! RenderBox || view is! RenderBox || !box.hasSize || !view.hasSize) return true;
    final place = box.localToGlobal(Offset.zero, ancestor: view);
    // A row that the list keeps although it is far away has no place at all.
    if (!place.isFinite) return false;
    // Only the outermost list reaches the lower edge of the screen.
    final below = list == _lists.last ? covered : 0.0;
    final (part, window) = (place & box.size, Offset.zero & Size(view.size.width, view.size.height - below));
    if (!part.overlaps(window)) return false;
    return part.intersect(window).height >= enough * math.min(part.height, window.height);
  }
}

/// Plays an animation from 0 to 1 once, as soon as the part is seen. Afterwards it stays at its end.
///
/// For a picture that explains something by moving: it may not start while it is still below the edge of the screen.
class PlayOnce extends StatefulWidget {
  const PlayOnce({
    required this.duration,
    required this.builder,
    super.key,
    this.wait = Duration.zero,
    this.play = true,
    this.id,
    this.covered = 0,
  });

  /// The height that something floating covers at the lower edge of the screen, such as the navigation bar.
  final double covered;

  final Duration duration;

  /// How long it stands at its start first, for a part that follows another one.
  final Duration wait;

  /// False as long as something else has to happen before.
  final bool play;

  /// The name of the part on its page, where a list builds it again whenever it is scrolled back: it does not play twice.
  final String? id;
  final Widget Function(BuildContext context, Animation<double> way) builder;

  @override
  State<PlayOnce> createState() => _PlayOnceState();
}

class _PlayOnceState extends State<PlayOnce> with SingleTickerProviderStateMixin, SightState {
  late final AnimationController _way = AnimationController(vsync: this, duration: widget.wait + widget.duration);
  late final CurvedAnimation _shown = CurvedAnimation(
    parent: _way,
    curve: Interval(widget.wait.inMicroseconds / _way.duration!.inMicroseconds, 1),
  );

  @override
  double get enough => 0.6;

  @override
  double get covered => widget.covered;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    onSight();
  }

  @override
  void didUpdateWidget(PlayOnce old) {
    super.didUpdateWidget(old);
    onSight();
  }

  /// Whether it has played before, as the page remembers it.
  bool get _played => switch (widget.id) {
    final id? => PageStorage.maybeOf(context)?.readState(context, identifier: id) == true,
    null => false,
  };

  @override
  void onSight() {
    if (_way.isCompleted) return;
    if (context.stillMotion || (!_way.isAnimating && _played)) {
      _way.value = 1;
    } else if (widget.play && isPlaced && inSight && !_way.isAnimating) {
      _way.forward();
      if (widget.id case final id?) PageStorage.maybeOf(context)?.writeState(context, true, identifier: id);
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shown);
}
