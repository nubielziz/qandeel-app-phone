import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The four tabs of the app, in the order of the bar.
enum AppTab {
  home('Home', LucideIcons.house),
  services('Services', LucideIcons.layoutGrid),
  orders('Orders', LucideIcons.listOrdered),
  wallet('Wallet', LucideIcons.wallet);

  const AppTab(this.label, this.icon);

  final String label;
  final LucideIcon icon;
}

/// The floating bar at the bottom of the tabs.
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({required this.tab, required this.onTab, super.key, this.runningOrders = 0});

  static const _height = 64.0;
  static const _side = 16.0;

  final AppTab tab;
  final ValueChanged<AppTab> onTab;

  /// The gold number on the Orders tab; null until it was read for the first time.
  final int? runningOrders;

  static double _below(BuildContext context) => math.max(26, MediaQuery.viewPaddingOf(context).bottom + 2);

  /// What a tab leaves free at its end, so that its last entry can be scrolled over the bar.
  static double roomOf(BuildContext context) => _height + _below(context) + 24;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(_height / 2);
    final below = _below(context);
    return SizedBox(
      height: _height + below + 34,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The page fades out under the bar.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [colors.page.withValues(alpha: 0), colors.page],
                    stops: const [0, 0.72],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: _side,
            right: _side,
            bottom: below,
            height: _height,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Main navigation',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.over,
                  borderRadius: corners,
                  boxShadow: [
                    ...colors.floatShadow,
                    BoxShadow(color: colors.navigationLine, spreadRadius: 1),
                  ],
                ),
                child: CustomPaint(
                  foregroundPainter: TopLight(corners, colors.sheen),
                  child: Row(
                    children: [
                      for (final entry in AppTab.values)
                        Expanded(
                          child: _TabItem(
                            entry,
                            chosen: entry == tab,
                            onTap: () => onTab(entry),
                            count: entry == AppTab.orders ? runningOrders : 0,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PillPainter extends CustomPainter {
  const _PillPainter(this.on, this.color);

  final double on;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (on == 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: size.center(Offset.zero), width: size.width * (0.4 + 0.6 * on), height: size.height),
        Radius.circular(size.height / 2),
      ),
      Paint()..color = color.withValues(alpha: color.a * on),
    );
  }

  @override
  bool shouldRepaint(_PillPainter old) => old.on != on || old.color != color;
}

class _TabItem extends StatelessWidget {
  const _TabItem(this.tab, {required this.chosen, required this.onTap, required this.count});

  final AppTab tab;
  final bool chosen;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      selected: chosen,
      label: (count ?? 0) == 0 ? tab.label : '${tab.label}, $count running',
      radius: BorderRadius.circular(20),
      child: Between(
        on: chosen,
        duration: Motion.tab,
        builder: (context, on, _) {
          final ink = Color.lerp(colors.inkFaint, colors.navigationInk, on)!;
          return Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 54,
                    height: 30,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // The pill grows from the middle of the icon.
                        Positioned.fill(child: CustomPaint(painter: _PillPainter(on, colors.navigationPill))),
                        DrawnIcon(tab.icon, size: 22, stroke: 2 + 0.4 * on, color: ink, first: false, chosen: chosen),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tab.label,
                    maxLines: 1,
                    // The bar keeps its height, so its words grow only a little; the large text is read out.
                    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                    style: AppType.tiny.copyWith(color: ink, fontWeight: chosen ? FontWeight.w700 : FontWeight.w600),
                  ),
                ],
              ),
              if (tab == AppTab.orders)
                Positioned.fill(
                  top: 8,
                  child: LayoutBuilder(
                    builder: (context, box) => Padding(
                      padding: EdgeInsets.only(left: box.maxWidth / 2 + 6),
                      child: Align(
                        alignment: Alignment.topLeft,
                        // Another one once the number is known: the first that is read is no news.
                        child: Pop(
                          key: ValueKey(count != null),
                          signal: count,
                          child: switch (count) {
                            final count? when count > 0 => CountBadge(
                              count,
                              ground: AppColors.gold,
                              ink: AppColors.onGold,
                              size: 16,
                            ),
                            _ => const SizedBox.shrink(),
                          },
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
