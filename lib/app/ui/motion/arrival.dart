import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Lets [child] rise 12 dp and fade in once [play] is true. It stays where it is afterwards.
class RiseIn extends StatefulWidget {
  const RiseIn({required this.child, super.key, this.play = true, this.order = 0, this.rises = true});

  final Widget child;
  final bool play;

  /// The place in a group: each one starts a little after the one before.
  final int order;

  /// False for a fade alone.
  final bool rises;

  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final Duration _wait = Motion.step * widget.order.clamp(0, Motion.steps);
  late final AnimationController _arrival = AnimationController(vsync: this, duration: _wait + Motion.enter);
  late final CurvedAnimation _shown = CurvedAnimation(
    parent: _arrival,
    curve: Interval(_wait.inMicroseconds / _arrival.duration!.inMicroseconds, 1, curve: Motion.enterCurve),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _start();
  }

  @override
  void didUpdateWidget(RiseIn old) {
    super.didUpdateWidget(old);
    _start();
  }

  void _start() {
    if (!widget.play || _arrival.isCompleted) return;
    context.stillMotion ? _arrival.value = 1 : _arrival.forward();
  }

  @override
  void dispose() {
    _shown.dispose();
    _arrival.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _shown,
    child: AnimatedBuilder(
      animation: _shown,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, widget.rises ? Motion.rise * (1 - _shown.value) : 0), child: child),
      child: widget.child,
    ),
  );
}

/// The rest of a page that a picture flies to: it fades in once the picture has arrived.
class AfterFlight extends StatelessWidget {
  const AfterFlight({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    final way = route?.animation ?? kAlwaysCompleteAnimation;
    return AnimatedBuilder(
      animation: way,
      // The page is built once out of sight, to find the place the picture flies to. Its way counts as complete then.
      builder: (context, child) =>
          RiseIn(play: way.isCompleted && !(route?.offstage ?? false), rises: false, child: child!),
      child: child,
    );
  }
}

/// Remembers when the entries of a list came, so that each arrives once: the first ones rise, later pages only fade in, and what
/// is scrolled into view or refreshed is simply there.
///
/// Give it another key when the list becomes another list, for example for another filter.
class Arrivals extends StatefulWidget {
  const Arrivals({required this.count, required this.child, super.key});

  /// How many entries the list has now.
  final int count;
  final Widget child;

  @override
  State<Arrivals> createState() => _ArrivalsState();
}

enum _Way {
  rise,

  /// After the eighth entry: fades in with it, so that nothing below stands there before what is above.
  follow,
  fade,
  none,
}

class _ArrivalsState extends State<Arrivals> {
  /// Where each page of the list starts, and when it came.
  final List<(int, Duration)> _pages = [];
  int _known = 0;

  @override
  void initState() {
    super.initState();
    _note();
  }

  @override
  void didUpdateWidget(Arrivals old) {
    super.didUpdateWidget(old);
    _note();
  }

  void _note() {
    // Read again from its first page, the list forgets the later ones: they are new when they come back.
    _pages.removeWhere((page) => page.$1 >= widget.count);
    if (widget.count > _known) _pages.add((_known, SchedulerBinding.instance.currentFrameTimeStamp));
    _known = widget.count;
  }

  _Way _wayOf(int index) {
    final page = _pages.lastWhere((page) => page.$1 <= index, orElse: () => (0, Duration.zero));
    final age = SchedulerBinding.instance.currentFrameTimeStamp - page.$2;
    if (age > Motion.touch) return _Way.none;
    if (page.$1 > 0) return _Way.fade;
    return index < Motion.steps ? _Way.rise : _Way.follow;
  }

  @override
  Widget build(BuildContext context) => _ArrivalsScope(state: this, child: widget.child);
}

class _ArrivalsScope extends InheritedWidget {
  const _ArrivalsScope({required this.state, required super.child});

  final _ArrivalsState state;

  @override
  bool updateShouldNotify(_ArrivalsScope old) => false;
}

/// One entry of a list inside [Arrivals].
class Arrival extends StatefulWidget {
  const Arrival({required this.index, required this.child, super.key});

  final int index;
  final Widget child;

  @override
  State<Arrival> createState() => _ArrivalState();
}

class _ArrivalState extends State<Arrival> {
  late final _Way _way = context.getInheritedWidgetOfExactType<_ArrivalsScope>()!.state._wayOf(widget.index);

  @override
  Widget build(BuildContext context) => switch (_way) {
    _Way.rise => RiseIn(order: widget.index, child: widget.child),
    _Way.follow => RiseIn(order: Motion.steps, rises: false, child: widget.child),
    _Way.fade => RiseIn(rises: false, child: widget.child),
    _Way.none => widget.child,
  };
}
