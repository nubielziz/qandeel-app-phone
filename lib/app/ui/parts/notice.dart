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

  /// Something worked, such as "Profile updated".
  void done(String text, {NoticeAction? action}) => _show(_Notice(text, LucideIcons.circleCheck, action));

  /// Something did not work, and what is on screen stays as it was.
  void problem(String text, {NoticeAction? action}) => _show(_Notice(text, LucideIcons.triangleAlert, action));

  void _show(_Notice notice) {
    _end?.cancel();
    setState(() => _notice = notice);
    // Reading by ear takes longer, and so does reaching for a button.
    final slow = MediaQuery.accessibleNavigationOf(context) || notice.action != null ? 2 : 1;
    _end = Timer(Motion.notice * slow, _hide);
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
  final LucideIcon icon;
  final NoticeAction? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: action == null
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
            : const EdgeInsets.fromLTRB(16, 2, 4, 2),
        decoration: BoxDecoration(
          color: colors.notice,
          borderRadius: BorderRadius.circular(12),
          boxShadow: colors.floatShadow,
        ),
        child: Row(
          children: [
            AppIcon(icon, size: 20, color: colors.noticeIcon),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: AppType.bodyStrong.copyWith(color: colors.onNotice, decoration: TextDecoration.none),
              ),
            ),
            if (action case (:final label, :final onTap)) ...[
              const SizedBox(width: 8),
              Pressable(
                onTap: onTap,
                radius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    style: AppType.buttonSmall.copyWith(color: colors.noticeIcon, decoration: TextDecoration.none),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
