import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Shows one short message at a time over the lower edge of every page. A new one takes the place of the old one.
class NoticeHost extends StatefulWidget {
  const NoticeHost({required this.child, super.key});

  final Widget child;

  static NoticeHostState of(BuildContext context) => context.getInheritedWidgetOfExactType<_NoticeScope>()!.state;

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

  /// Something worked, such as "Profile updated". The answer takes the message away before its time.
  VoidCallback done(String text, {NoticeAction? action}) => _show(_Notice(text, LucideIcons.circleCheck, action));

  /// Something did not work, and what is on screen stays as it was.
  void problem(String text, {NoticeAction? action}) => _show(_Notice(text, LucideIcons.triangleAlert, action));

  VoidCallback _show(_Notice notice) {
    _end?.cancel();
    setState(() => _notice = notice);
    // Reading by ear takes longer, and so does reaching for a button.
    final slow = MediaQuery.accessibleNavigationOf(context) || notice.action != null ? 2 : 1;
    _end = Timer(Motion.notice * slow, _hide);
    return () => identical(notice, _notice) ? _hide() : null;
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
    return _NoticeScope(
      state: this,
      child: Stack(
        children: [
          widget.child,
          Positioned(
            left: 16 + view.viewPadding.left,
            right: 16 + view.viewPadding.right,
            // Over the navigation of the tabs and the main button of a page.
            bottom: math.max(view.viewInsets.bottom + 12, view.viewPadding.bottom + 80),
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
                      // By then another one may be there, which stays.
                      onDismissed: (_) => identical(notice, _notice) ? _hide() : null,
                      child: Notice(
                        notice.text,
                        icon: notice.icon,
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

class _NoticeScope extends InheritedWidget {
  const _NoticeScope({required this.state, required super.child});

  final NoticeHostState state;

  @override
  bool updateShouldNotify(_NoticeScope old) => false;
}

/// The look of one message.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = LucideIcons.circleCheck, this.action});

  final String text;

  /// The check of something that worked is green, any other one has the ink of the text.
  final LucideIcon icon;
  final NoticeAction? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final row = Row(
      children: [
        AppIcon(icon, size: 20, color: icon == LucideIcons.circleCheck ? colors.noticeIcon : colors.onNotice),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              text,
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
