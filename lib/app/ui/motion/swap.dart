import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// The pages that still leave, each once: one that went and came back within the time of a fade leaves twice, and a [Stack] takes
/// every key only once.
Iterable<Widget> _leaving(List<Widget> pages) => {for (final page in pages) page.key: page}.values;

/// Shows [waiting] while [ready] is false, but only after 200 ms, and fades into [child] when it is ready.
///
/// A fast answer shows no skeleton at all. The skeleton has the size of the content, so nothing jumps.
class LoadingSwap extends StatefulWidget {
  const LoadingSwap({required this.ready, required this.waiting, required this.child, super.key});

  final bool ready;
  final Widget waiting;
  final Widget child;

  @override
  State<LoadingSwap> createState() => _LoadingSwapState();
}

class _LoadingSwapState extends State<LoadingSwap> {
  Timer? _patience;
  bool _late = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void didUpdateWidget(LoadingSwap old) {
    super.didUpdateWidget(old);
    if (old.ready != widget.ready) _wait();
  }

  void _wait() {
    _patience?.cancel();
    _late = false;
    if (!widget.ready) _patience = Timer(Motion.patience, () => setState(() => _late = true));
  }

  @override
  void dispose() {
    _patience?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(Motion.enter),
    reverseDuration: context.motion(Motion.exit),
    layoutBuilder: (current, previous) =>
        Stack(alignment: Alignment.topCenter, children: [..._leaving(previous), ?current]),
    child: widget.ready
        ? KeyedSubtree(key: const ValueKey('content'), child: widget.child)
        : KeyedSubtree(
            key: const ValueKey('waiting'),
            // Keeps its place from the first moment, so the page does not jump when it appears.
            child: AnimatedOpacity(
              opacity: _late ? 1 : 0,
              duration: context.motion(Motion.enter),
              child: widget.waiting,
            ),
          ),
  );
}

/// Fades a new page in over the old one, which stays whole until it is covered: through two half-transparent pages the window
/// would shine.
class PageSwap extends StatelessWidget {
  const PageSwap({required this.child, super.key});

  /// Another key or another type is another page.
  final Widget child;

  /// One and the same function for every build: with a new one the switcher would start the pages that already leave again.
  static Widget _over(Widget child, Animation<double> shown) => FadeTransition(opacity: _OnlyIn(shown), child: child);

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(Motion.enter),
    switchInCurve: Motion.enterCurve,
    transitionBuilder: _over,
    layoutBuilder: (current, previous) => Stack(
      fit: StackFit.expand,
      children: [
        // A page that leaves is no longer read out.
        for (final page in [..._leaving(previous), ?current])
          ExcludeSemantics(key: page.key, excluding: page != current, child: page),
      ],
    ),
    child: child,
  );
}

/// Follows its parent up, but not down again.
class _OnlyIn extends Animation<double> with AnimationWithParentMixin<double> {
  _OnlyIn(this.parent);

  @override
  final Animation<double> parent;
  double _highest = 0;

  @override
  double get value => _highest = max(_highest, parent.value);
}
