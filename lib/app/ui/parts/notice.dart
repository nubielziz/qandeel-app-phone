import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Shows one short message at a time over the lower edge of every page. A new one takes the place of the old one.
class NoticeHost extends StatefulWidget {
  const NoticeHost({required this.child, super.key});

  final Widget child;

  static NoticeHostState of(BuildContext context) => maybeOf(context)!;

  static NoticeHostState? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<_NoticeScope>()?.state;

  /// How much of the screen a bar may lift a message at most: over a sheet that fills the screen it stands before the sheet.
  static const _highest = 0.65;

  @override
  State<NoticeHost> createState() => NoticeHostState();
}

@immutable
class _Notice {
  const _Notice(this.text, this.icon, this.action);

  final String text;
  final LucideIcon icon;
  final NoticeAction? action;
}

/// What a message offers, such as "Open" after a file was saved.
typedef NoticeAction = ({String label, VoidCallback onTap});

class NoticeHostState extends State<NoticeHost> {
  _Notice? _notice;
  Timer? _end;

  /// The bars at the lower edge of the open pages, and the one that is seen.
  final _floors = <_NoticeFloorState>{};
  ({double height, bool onKeyboard}) _floor = (height: 0, onKeyboard: false);

  /// Asks the bars after the layout that changed them.
  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    var floor = (height: 0.0, onKeyboard: false);
    var onBar = 0.0;
    for (final bar in _floors) {
      if (bar.widget.onBar) {
        onBar = math.max(onBar, bar._height);
      } else if (bar._height > floor.height) {
        floor = (height: bar._height, onKeyboard: bar.widget.onKeyboard);
      }
    }
    floor = (height: floor.height + onBar, onKeyboard: floor.onKeyboard);
    if (floor != _floor) setState(() => _floor = floor);
  });

  /// Something worked, such as "Profile updated". The answer takes the message away before its time.
  VoidCallback done(String text, {NoticeAction? action}) => _show(_Notice(text, LucideIcons.circleCheck, action));

  /// Something did not work, and what is on screen stays as it was.
  void problem(String text, {NoticeAction? action}) => _show(_Notice(text, LucideIcons.triangleAlert, action));

  /// Something happened elsewhere, with the mark of what it is about. The answer takes the message away before its time.
  VoidCallback news(String text, {required LucideIcon icon, NoticeAction? action}) =>
      _show(_Notice(text, icon, action));

  VoidCallback _show(_Notice notice) {
    _end?.cancel();
    setState(() => _notice = notice);
    final listens = MediaQuery.accessibleNavigationOf(context);
    final hasButton = notice.action != null;
    // Reading by ear takes longer, and so does reaching for a button. Who does both would not find the button in time,
    // so the notice stays until it is used or dismissed.
    if (!(listens && hasButton)) _end = Timer(Motion.notice * (listens || hasButton ? 2 : 1), _hide);
    return () => _leave(notice);
  }

  /// By now another one may be there, which stays.
  void _leave(_Notice notice) => identical(notice, _notice) ? _hide() : null;

  /// The person has moved on to something else, over which the last message has nothing to say.
  void clear() {
    if (_notice != null) _hide();
  }

  void _hide() {
    _end?.cancel();
    if (mounted) setState(() => _notice = null);
  }

  @override
  void dispose() {
    _end?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = MediaQuery.of(context);
    final notice = _notice;
    final keyboard = view.viewInsets.bottom;
    final (:height, :onKeyboard) = _floor;
    return _NoticeScope(
      state: this,
      child: Stack(
        children: [
          widget.child,
          AnimatedPositioned(
            duration: context.motion(Motion.enter),
            curve: Motion.enterCurve,
            left: 16 + view.viewPadding.left,
            right: 16 + view.viewPadding.right,
            // Over the lower bar of a page, and without one over the navigation of the tabs.
            bottom: math.min(
              view.size.height * NoticeHost._highest,
              math.max(
                keyboard + 12,
                height > 0 ? height + (onKeyboard ? keyboard : 0) + 16 : view.viewPadding.bottom + 80,
              ),
            ),
            child: AnimatedSwitcher(
              duration: context.motion(Motion.enter),
              reverseDuration: context.motion(Motion.exit),
              switchInCurve: Motion.enterCurve,
              switchOutCurve: Motion.exitBackCurve,
              transitionBuilder: (child, shown) => FadeTransition(
                opacity: shown,
                child: AnimatedBuilder(
                  animation: shown,
                  builder: (context, child) =>
                      Transform.translate(offset: Offset(0, Motion.rise * (1 - shown.value)), child: child),
                  child: child,
                ),
              ),
              child: notice == null
                  ? const SizedBox(width: double.infinity)
                  : Dismissible(
                      key: ObjectKey(notice),
                      direction: DismissDirection.down,
                      movementDuration: Motion.exit,
                      resizeDuration: null,
                      onDismissed: (_) => _leave(notice),
                      child: Notice(
                        notice.text,
                        icon: notice.icon,
                        onDismiss: () => _leave(notice),
                        action: switch (notice.action) {
                          (:final label, :final onTap) => (
                            label: label,
                            onTap: () {
                              // While it fades out a second tap would do it again.
                              if (!identical(notice, _notice)) return;
                              _hide();
                              onTap();
                            },
                          ),
                          null => null,
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The lower bar of a page, or a sheet with its buttons. A notice stands over it.
class NoticeFloor extends StatefulWidget {
  const NoticeFloor({required this.child, super.key, this.onKeyboard = false, this.onBar = false});

  final Widget child;

  /// Whether it is not the bar itself but stands on it, as keys that are pressed all the time.
  final bool onBar;

  /// Whether it stands on the keyboard. The lower bar of a frame reaches down behind it.
  final bool onKeyboard;

  @override
  State<NoticeFloor> createState() => _NoticeFloorState();
}

class _NoticeFloorState extends State<NoticeFloor> {
  NoticeHostState? _host;

  /// Nothing while another page or a sheet lies over it.
  double get _height => ModalRoute.isCurrentOf(context) ?? true ? context.size!.height : 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Asked for here as well, so that a page that opens over this one is noticed.
    ModalRoute.isCurrentOf(context);
    _host = NoticeHost.maybeOf(context)
      ?.._floors.add(this)
      .._measure();
  }

  @override
  void dispose() {
    _host
      ?.._floors.remove(this)
      .._measure();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<SizeChangedLayoutNotification>(
    onNotification: (_) {
      _host?._measure();
      return false;
    },
    child: SizeChangedLayoutNotifier(child: widget.child),
  );
}

class _NoticeScope extends InheritedWidget {
  const _NoticeScope({required this.state, required super.child});

  final NoticeHostState state;

  @override
  bool updateShouldNotify(_NoticeScope old) => false;
}

/// The look of one message.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = LucideIcons.circleCheck, this.action, this.onDismiss});

  final String text;

  /// The check of something that worked is green, any other one has the ink of the text.
  final LucideIcon icon;
  final NoticeAction? action;

  /// What TalkBack offers to take it away.
  final VoidCallback? onDismiss;

  /// Enough for every sentence of the app at the usual size. At twice that size a longer one would hide the page.
  static const _lines = 5;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final row = Row(
      children: [
        DrawnIcon(icon, size: 20, color: icon == LucideIcons.circleCheck ? colors.noticeIcon : colors.onNotice),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              text,
              maxLines: _lines,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodyStrong.copyWith(color: colors.onNotice, decoration: TextDecoration.none),
            ),
          ),
        ),
        if (action case final action? when !context.largeText) ...[const SizedBox(width: 8), _button(colors, action)],
      ],
    );
    return Semantics(
      liveRegion: true,
      container: true,
      onDismiss: onDismiss,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: EdgeInsets.fromLTRB(16, 2, action == null ? 16 : 4, 2),
        decoration: BoxDecoration(
          color: colors.notice,
          borderRadius: BorderRadius.circular(12),
          boxShadow: colors.floatShadow,
        ),
        // A large text needs the whole width for itself.
        child: switch (action) {
          final action? when context.largeText => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(padding: const EdgeInsets.only(right: 12), child: row),
              _button(colors, action),
            ],
          ),
          _ => row,
        },
      ),
    );
  }

  static Widget _button(AppColors colors, NoticeAction action) => Pressable(
    onTap: action.onTap,
    radius: BorderRadius.circular(12),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            action.label,
            style: AppType.buttonSmall.copyWith(color: colors.noticeIcon, decoration: TextDecoration.none),
          ),
        ),
      ),
    ),
  );
}
