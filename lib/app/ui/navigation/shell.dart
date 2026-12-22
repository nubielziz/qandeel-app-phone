import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/page.dart';

/// The four tabs with the bar under them. A tab is built when it is first opened and keeps its place afterwards.
class Shell extends StatefulWidget {
  const Shell({required this.pageOf, super.key, this.onOpen, this.runningOrders = 0});

  final Widget Function(AppTab tab) pageOf;

  /// Runs when the person goes to a tab.
  final VoidCallback? onOpen;
  final int? runningOrders;

  static ShellState of(BuildContext context) => context.findAncestorStateOfType<ShellState>()!;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  AppTab _tab = AppTab.home;
  final Set<AppTab> _opened = {AppTab.home};

  void open(AppTab tab) {
    setState(() {
      _tab = tab;
      _opened.add(tab);
    });
    widget.onOpen?.call();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Back leads home first, and from there out of the app.
    canPop: _tab == AppTab.home,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) open(AppTab.home);
    },
    child: AppPage(
      child: Stack(
        children: [
          for (final tab in AppTab.values)
            if (_opened.contains(tab))
              Positioned.fill(
                key: ValueKey(tab),
                // A keyboard goes through the whole page before it comes to the bar.
                child: FocusTraversalGroup(
                  child: _FadeThrough(shown: tab == _tab, child: widget.pageOf(tab)),
                ),
              ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FocusTraversalGroup(
              child: AppNavigationBar(tab: _tab, onTab: open, runningOrders: widget.runningOrders),
            ),
          ),
        ],
      ),
    ),
  );
}

/// One tab goes in the first third of the time, the other one comes in the rest. Each continues from where it is.
class _FadeThrough extends StatefulWidget {
  const _FadeThrough({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  State<_FadeThrough> createState() => _FadeThroughState();
}

class _FadeThroughState extends State<_FadeThrough> with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(vsync: this, duration: Motion.tab, value: 0);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // The first tab is simply there; one that is opened later fades in.
    if (Shell.of(context)._opened.length == 1) {
      _shown.value = 1;
    } else {
      _go();
    }
  }

  @override
  void didUpdateWidget(_FadeThrough old) {
    super.didUpdateWidget(old);
    if (old.shown != widget.shown) _go();
  }

  void _go() {
    final target = widget.shown ? 1.0 : 0.0;
    if (context.stillMotion) {
      _shown.value = target;
    } else {
      _shown.animateTo(target, duration: Motion.tab, curve: widget.shown ? Motion.tabIn : Motion.tabOut);
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: widget.shown,
    child: ExcludeFocus(
      excluding: !widget.shown,
      child: IgnorePointer(
        ignoring: !widget.shown,
        child: AnimatedBuilder(
          animation: _shown,
          builder: (context, child) => Offstage(
            offstage: !widget.shown && _shown.value == 0,
            child: Opacity(
              opacity: _shown.value,
              child: Transform.scale(scale: lerpDouble(Motion.tabFrom, 1, _shown.value), child: child),
            ),
          ),
          child: ExcludeSemantics(
            excluding: !widget.shown,
            child: RefreshOffer(child: widget.child),
          ),
        ),
      ),
    ),
  );
}
