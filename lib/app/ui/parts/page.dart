import 'dart:math' as math;

import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// The frame of every screen. It reaches under the system bars; [bar] and [bottom] keep their own distance to them.
class AppPage extends StatelessWidget {
  const AppPage({required this.child, super.key, this.bar, this.bottom, this.color, this.overDark});

  /// The distance of the content to the sides of the phone.
  static const side = 16.0;

  final Widget child;

  /// Stays above the content, as a [TopBar].
  final Widget? bar;

  /// Stays under the content, as a [BottomBar]. It rises with the keyboard.
  final Widget? bottom;
  final Color? color;

  /// Whether the page is dark in both themes, so that the signs of the system bars are light.
  final bool? overDark;

  @override
  Widget build(BuildContext context) {
    final dark = overDark ?? Theme.of(context).brightness == Brightness.dark;
    final ground = color ?? context.colors.page;
    return AnnotatedRegion(
      value: systemBars(context, overDark: dark, ground: ground),
      child: Scaffold(
        backgroundColor: ground,
        bottomNavigationBar: bottom == null ? null : _beside(bottom!),
        body: DefaultTextStyle.merge(
          style: AppType.body.copyWith(color: overDark ?? false ? AppColors.onStage : context.colors.ink),
          child: _beside(
            bar == null
                ? child
                // The context inside the frame: it already took the keyboard and the lower bar out of the distances.
                : Builder(
                    builder: (context) => Column(
                      children: [
                        bar!,
                        Expanded(
                          child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// A phone on its side has its camera or the system's buttons there.
  static Widget _beside(Widget part) => SafeArea(top: false, bottom: false, child: part);
}

/// The bar of a page that opened over another one: back, the title and at most two actions.
class TopBar extends StatelessWidget {
  const TopBar(this.title, {super.key, this.actions = const [], this.color, this.close = false, this.onBack});

  final String title;
  final List<Widget> actions;

  /// The colour of the title and the arrow, on a stage or a picture.
  final Color? color;

  /// Whether the page closes instead of going back, as the camera does.
  final bool close;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.colors.ink;
    return Padding(
      padding: EdgeInsets.fromLTRB(4, MediaQuery.paddingOf(context).top, 4, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            AppIconButton(
              close ? LucideIcons.x : LucideIcons.arrowLeft,
              label: close ? 'Close' : 'Back',
              size: 24,
              color: ink,
              onTap: onBack ?? () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                header: true,
                namesRoute: true,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.heading.copyWith(color: ink),
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// The large title of a tab, with the bell at its end.
class TabHeader extends StatelessWidget {
  const TabHeader(this.title, {super.key, this.end});

  final String title;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(AppPage.side, MediaQuery.paddingOf(context).top, 4, 0),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              namesRoute: true,
              child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppType.tabTitle),
            ),
          ),
          ?end,
        ],
      ),
    ),
  );
}

/// The bell with the number of unread notifications. It swings once when the number grows.
class BellButton extends StatefulWidget {
  const BellButton({required this.unread, required this.onTap, super.key, this.color});

  final int unread;
  final VoidCallback? onTap;
  final Color? color;

  @override
  State<BellButton> createState() => _BellButtonState();
}

class _BellButtonState extends State<BellButton> {
  int _news = 0;

  @override
  void didUpdateWidget(BellButton old) {
    super.didUpdateWidget(old);
    if (widget.unread > old.unread) _news++;
  }

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: widget.onTap,
    label: switch (widget.unread) {
      0 => 'Notifications',
      1 => 'Notifications, 1 unread',
      final count => 'Notifications, $count unread',
    },
    radius: BorderRadius.circular(24),
    child: SizedBox.square(
      dimension: 48,
      child: Stack(
        children: [
          Center(
            child: Swing(
              signal: _news,
              child: AppIcon(LucideIcons.bell, size: 22, color: widget.color),
            ),
          ),
          if (widget.unread > 0) Positioned(top: 5, right: 4, child: CountBadge(widget.unread)),
        ],
      ),
    ),
  );
}

/// The bar at the bottom of a page that carries its main button.
class BottomBar extends StatelessWidget {
  const BottomBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // The larger of both: a keyboard on its way up is lower than the system bar at first.
    final below = MediaQuery.viewPaddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.over,
        border: Border(top: BorderSide(color: colors.navigationLine)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, math.max(keyboard + 14, 10 + below)),
        child: DefaultTextStyle.merge(
          style: AppType.body.copyWith(color: colors.ink),
          child: child,
        ),
      ),
    );
  }
}
