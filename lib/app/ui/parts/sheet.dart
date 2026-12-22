import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/take_back.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a sheet from the lower edge. It follows the finger, settles on a spring and closes with a fling; the back gesture and a
/// tap beside it close it too. In its first moment it takes no tap: a finger in a hurry may still be at the button that opened it.
///
/// [list] is a tall sheet with rows of its own cards: it takes the ground of a page and the height it can get.
Future<T?> showSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String label = 'Sheet',
  bool list = false,
}) {
  // What an earlier step said would lie over the new one.
  NoticeHost.maybeOf(context)?.clear();
  return Navigator.of(context, rootNavigator: true).push<T>(_SheetRoute<T>(builder, label, list: list));
}

class _SheetRoute<T> extends PopupRoute<T> {
  _SheetRoute(this.builder, this.label, {required this.list});

  final WidgetBuilder builder;
  final String label;
  final bool list;

  /// The speed of the finger that let go, in sheets per second.
  double _speed = 0;
  bool _still = false;

  bool _takesTaps = false;
  Timer? _calm;

  @override
  TickerFuture didPush() {
    // Counted from the first picture of it, however long a slow phone needs for that.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isActive) return;
      _calm = Timer(Motion.calm, () {
        _takesTaps = true;
        changedInternalState();
      });
    });
    return super.didPush();
  }

  @override
  void dispose() {
    _calm?.cancel();
    super.dispose();
  }

  @override
  Color get barrierColor => AppColors.scrim;

  @override
  bool get barrierDismissible => _takesTaps;

  @override
  String get barrierLabel => 'Close';

  @override
  Duration get transitionDuration => _still ? Motion.exit : Motion.enter;

  @override
  void install() {
    _still = MediaQuery.disableAnimationsOf(navigator!.context);
    super.install();
  }

  @override
  Simulation? createSimulation({required bool forward}) {
    if (_still) return null;
    return SpringSimulation(
      forward ? Motion.settle : Motion.leave,
      controller!.value,
      forward ? 1 : 0,
      _speed,
      snapToEnd: true,
    );
  }

  /// Nothing that a finger still does may bring a sheet back that is on its way out.
  void drag(double part) {
    if (isCurrent) controller!.value += part;
  }

  /// The finger let go with [speed], upwards positive.
  void release(double speed) {
    if (!isCurrent) return;
    _speed = speed;
    if (speed < -_flingSpeed || (speed <= _flingSpeed && controller!.value < 0.5)) {
      navigator!.pop();
    } else {
      settle(speed);
    }
  }

  void settle(double speed) {
    if (!isCurrent) return;
    if (_still) {
      controller!.value = 1;
    } else {
      controller!.springTo(1, Motion.settle, velocity: speed);
    }
  }

  static const _flingSpeed = 1.2;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => _Sheet(
    route: this,
    label: label,
    child: Builder(builder: builder),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => Align(
    alignment: Alignment.bottomCenter,
    child: Padding(
      padding: EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top + (list ? 12 : 24)),
      child: AbsorbPointer(
        absorbing: !_takesTaps,
        child: _still
            ? FadeTransition(opacity: animation, child: child)
            : SlideTransition(
                position: animation.drive(Tween(begin: const Offset(0, 1), end: Offset.zero)),
                child: child,
              ),
      ),
    ),
  );
}

class _Sheet extends StatefulWidget {
  const _Sheet({required this.route, required this.label, required this.child});

  final _SheetRoute<Object?> route;
  final String label;
  final Widget child;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  /// Whether the finger on a list inside the sheet moves the sheet.
  bool _pulled = false;

  double get _height => context.size!.height;

  void _drag(double down) => widget.route.drag(-down / _height);

  /// Lifts a sheet that was pulled down, by [up] at most, and tells how much of it that took.
  double _lift(double up) {
    final lifted = math.min(up, (1 - widget.route.animation!.value) * _height);
    _drag(-lifted);
    return lifted;
  }

  void _release(DragEndDetails end) => widget.route.release(-(end.primaryVelocity ?? 0) / _height);

  /// A list inside the sheet that is already at its top hands the rest of the pull to the sheet. A finger that turns back lifts the
  /// sheet first and moves the list again after that.
  bool _onScroll(ScrollNotification note) {
    if (note.metrics.axis != Axis.vertical) return false;
    switch (note) {
      case OverscrollNotification(:final overscroll, dragDetails: _?) when overscroll < 0:
        _pulled = true;
        _drag(-overscroll);
      case ScrollUpdateNotification(:final scrollDelta?, dragDetails: _?) when _pulled && scrollDelta > 0:
        note.takeBack(_lift(scrollDelta));
      // A list that has nowhere to go.
      case OverscrollNotification(:final overscroll, dragDetails: _?) when _pulled:
        _lift(overscroll);
      case ScrollEndNotification(:final dragDetails?) when _pulled:
        _pulled = false;
        _release(dragDetails);
      // The finger is up and the list flies on.
      case ScrollUpdateNotification(dragDetails: null) when _pulled:
        _pulled = false;
        widget.route.settle(0);
      default:
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final view = MediaQuery.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final list = widget.route.list;
    final ground = !list
        ? colors.over
        : dark
        ? colors.surface
        : colors.page;
    final body = Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        // In the dark its ground is nearly that of the page behind it.
        boxShadow: [if (list && dark) BoxShadow(color: colors.lineStrong, spreadRadius: 1)],
      ),
      padding: EdgeInsets.only(
        top: 10,
        // The larger of both: a keyboard on its way up is lower than the system bar at first. A list runs under the bar
        // and has the room at its end.
        bottom: list ? view.viewInsets.bottom : math.max(view.viewInsets.bottom + 16, view.viewPadding.bottom + 10),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          bottom: false,
          child: DefaultTextStyle.merge(
            style: AppType.body.copyWith(color: colors.ink),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(color: colors.lineStrong, borderRadius: BorderRadius.circular(2)),
                ),
                Flexible(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(overscroll: false, physics: const ClampingScrollPhysics()),
                      child: widget.child,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return AnnotatedRegion(
      value: systemBars(context, ground: ground),
      sized: true,
      child: RawGestureDetector(
        excludeFromSemantics: true,
        gestures: {
          VerticalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<VerticalDragGestureRecognizer>(
            // A tap or a finger that trembles is no drag: the sheet goes on with what it does.
            () => VerticalDragGestureRecognizer()..onlyAcceptDragOnThreshold = true,
            (drag) => drag
              ..onUpdate = ((details) => _drag(details.delta.dy))
              ..onEnd = _release
              ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context),
          ),
        },
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: widget.label,
          // The rows of a list may lie under a notice, the buttons of a question not.
          child: list ? body : NoticeFloor(child: body),
        ),
      ),
    );
  }
}

/// The content of a sheet that asks or tells one thing: a title, a text and its buttons. It scrolls when the text is large.
class SheetMessage extends StatelessWidget {
  const SheetMessage({required this.title, required this.actions, super.key, this.icon, this.text, this.child});

  /// An [IconTile] over the title, for a question that weighs more than others.
  final Widget? icon;
  final String title;

  /// Every line of it is a paragraph.
  final String? text;

  /// More than words, for example a field.
  final Widget? child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(16, icon == null ? 20 : 18, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (icon case final icon?) ...[Align(alignment: Alignment.centerLeft, child: icon), const SizedBox(height: 16)],
        Heading.sheet(Text(title, style: AppType.title), onClose: () => Navigator.maybePop(context)),
        for (final paragraph in text?.split('\n') ?? const <String>[]) ...[
          const SizedBox(height: 10),
          Text(paragraph, style: AppType.body.copyWith(color: context.colors.inkSoft)),
        ],
        if (child case final child?) ...[const SizedBox(height: 18), child],
        const SizedBox(height: 20),
        for (final (index, action) in actions.indexed) ...[if (index > 0) const SizedBox(height: 10), action],
      ],
    ),
  );
}

/// The head of a sheet with a list: its title, a button to close it, and a box to find an entry.
class ListSheet extends StatelessWidget {
  const ListSheet({required this.title, required this.child, super.key, this.search});

  final String title;
  final Widget? search;

  /// A list; the room at its end is [endOf].
  final Widget child;

  /// The free room under the last row.
  static double endOf(BuildContext context) => MediaQuery.viewPaddingOf(context).bottom + 12;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 4, 0),
        child: Row(
          children: [
            Expanded(child: Heading.sheet(Text(title, style: AppType.title))),
            AppIconButton(LucideIcons.x, label: 'Close', onTap: () => Navigator.maybePop(context)),
          ],
        ),
      ),
      if (search case final search?)
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: search)
      else
        const SizedBox(height: 8),
      Expanded(child: child),
    ],
  );
}
