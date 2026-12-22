import 'dart:math' as math;

import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/calm.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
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

  /// Stays under the content, as a [BottomBar]. It rises with the keyboard, and takes no tap in its first moment.
  final Widget? bottom;
  final Color? color;

  /// Whether the page is dark in both themes, so that the signs of the system bars are light.
  final bool? overDark;

  @override
  Widget build(BuildContext context) {
    final ground = color ?? context.colors.page;
    return AnnotatedRegion(
      value: systemBars(context, overDark: overDark, ground: ground),
      child: Scaffold(
        backgroundColor: ground,
        bottomNavigationBar: bottom == null ? null : NoticeFloor(child: Calm(child: _beside(bottom!))),
        body: DefaultTextStyle.merge(
          style: AppType.body.copyWith(color: overDark ?? false ? AppColors.onStage : context.colors.ink),
          child: RefreshOffer(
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
      ),
    );
  }

  /// A phone on its side has its camera or the system's buttons there.
  static Widget _beside(Widget part) => SafeArea(top: false, bottom: false, child: part);
}

/// The bar of a page that opened over another one: back, the title and at most two actions.
class TopBar extends StatelessWidget {
  const TopBar(
    this.title, {
    super.key,
    this.spokenTitle,
    this.actions = const [],
    this.color,
    this.close = false,
    this.onBack,
  });

  final String title;

  /// The name that a screen reader says, where the page before it has the same [title]: Android is silent about a page
  /// whose name is not new.
  final String? spokenTitle;

  /// Each is as wide as an [AppIconButton].
  final List<Widget> actions;

  /// The colour of the title and the arrow, on a stage or a picture.
  final Color? color;

  /// Whether the page closes instead of going back, as Add funds and a placed order do.
  final bool close;
  final VoidCallback? onBack;

  static const _edge = 4.0;
  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.colors.ink;
    return Padding(
      padding: EdgeInsets.fromLTRB(_edge, MediaQuery.paddingOf(context).top, _edge, 0),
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
            const SizedBox(width: _gap),
            Expanded(
              // A page whose title stands in its content has none here.
              child: title.isEmpty
                  ? const SizedBox.shrink()
                  : Heading.page(
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textScaler: _scaler(context),
                        style: AppType.heading.copyWith(color: ink),
                      ),
                      label: spokenTitle,
                    ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }

  /// The person's text size, or as much of it as leaves the longest word of the title whole between the buttons.
  TextScaler _scaler(BuildContext context) {
    const style = AppType.heading;
    final chosen = MediaQuery.textScalerOf(context);
    final width = MediaQuery.sizeOf(context).width - 2 * _edge - _gap - 48 * (1 + actions.length);
    final words = TextPainter(
      text: TextSpan(text: title, style: style),
      textDirection: Directionality.of(context),
      textScaler: chosen,
    )..layout();
    final longest = words.minIntrinsicWidth;
    words.dispose();
    if (longest <= width) return chosen;
    return TextScaler.linear(math.max(1, chosen.scale(style.fontSize!) / style.fontSize! * width / longest));
  }
}

/// The large title of a tab, with the bell at its end.
class TabHeader extends StatelessWidget {
  const TabHeader(this.title, {super.key, this.end});

  final String title;
  final Widget? end;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(AppPage.side, MediaQuery.paddingOf(context).top + 8, 8, 0),
    // The bell is higher than the line of the title and hangs a little into the page, which begins where the title ends.
    child: Transform.translate(
      offset: const Offset(0, 2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Heading.page(Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppType.tabTitle)),
            ),
            ?end,
          ],
        ),
      ),
    ),
  );
}

/// The bell with the number of unread notifications. It swings once for every new [news].
class BellButton extends StatelessWidget {
  const BellButton({required this.unread, required this.onTap, super.key, this.news, this.color});

  final int unread;

  /// Another value each time something has arrived.
  final Object? news;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: switch (unread) {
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
              signal: news,
              child: AppIcon(LucideIcons.bell, size: 22, color: color),
            ),
          ),
          Positioned(
            top: 5,
            right: 4,
            // Always there, so that the first unread one swells too.
            child: Pop(signal: news, child: unread > 0 ? CountBadge(unread) : const SizedBox.shrink()),
          ),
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
    return AnnotatedRegion(
      // The page over it can be dark in both themes.
      value: systemBars(context, ground: colors.over),
      child: DecoratedBox(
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
      ),
    );
  }
}
