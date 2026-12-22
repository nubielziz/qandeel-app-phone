import 'dart:math' as math;

import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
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

/// The floating bar at the bottom of the tabs, with the scan button in its middle.
class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar({
    required this.tab,
    required this.onTab,
    required this.onScan,
    super.key,
    this.runningOrders = 0,
  });

  static const _height = 64.0;
  static const _side = 16.0;
  static const _ring = 92.0;

  /// How far the scan button and its ring reach over the bar.
  static const _over = 25.0;

  final AppTab tab;
  final ValueChanged<AppTab> onTab;

  /// Null while the camera page is not there.
  final VoidCallback? onScan;

  /// The gold number on the Orders tab.
  final int runningOrders;

  static double _below(BuildContext context) => math.max(26, MediaQuery.viewPaddingOf(context).bottom + 2);

  /// What a tab leaves free at its end, so that its last entry can be scrolled over the bar.
  static double roomOf(BuildContext context) => _height + _below(context) + 24;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(_height / 2);
    final below = _below(context);
    // A screen reader goes from left to right: the scan button lies higher and would come first.
    Widget item(AppTab entry) => Expanded(
      child: Semantics(
        sortKey: OrdinalSortKey(entry.index < 2 ? entry.index.toDouble() : entry.index + 1),
        child: _TabItem(
          entry,
          chosen: entry == tab,
          onTap: () => onTab(entry),
          count: entry == AppTab.orders ? runningOrders : 0,
        ),
      ),
    );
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
            height: _height + _over,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Main navigation',
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: _height,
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
                            item(AppTab.home),
                            item(AppTab.services),
                            const Expanded(child: SizedBox()),
                            item(AppTab.orders),
                            item(AppTab.wallet),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Semantics(
                    sortKey: const OrdinalSortKey(2),
                    child: _ScanButton(onTap: onScan),
                  ),
                ],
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

class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.onTap});

  static const _value = AlwaysStoppedAnimation(OrbitValue(260));

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: AppNavigationBar._ring,
    child: Orbit(
      size: const Size.square(AppNavigationBar._ring),
      value: _value,
      track: null,
      waits: false,
      child: Pressable(
        onTap: onTap,
        label: 'Scan an IMEI',
        radius: BorderRadius.circular(29),
        child: Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.colors.primary,
            shape: BoxShape.circle,
            boxShadow: AppColors.primaryShadow,
          ),
          child: const AppIcon(LucideIcons.scanLine, size: 26, stroke: 2.2, color: AppColors.onPrimary),
        ),
      ),
    ),
  );
}

class _TabItem extends StatelessWidget {
  const _TabItem(this.tab, {required this.chosen, required this.onTap, required this.count});

  final AppTab tab;
  final bool chosen;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      selected: chosen,
      label: count == 0 ? tab.label : '${tab.label}, $count running',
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
                        AppIcon(tab.icon, size: 22, stroke: 2 + 0.4 * on, color: ink),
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
              if (count > 0)
                Positioned.fill(
                  top: 8,
                  child: LayoutBuilder(
                    builder: (context, box) => Padding(
                      padding: EdgeInsets.only(left: box.maxWidth / 2 + 6),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: CountBadge(count, ground: AppColors.gold, ink: AppColors.onGold, size: 16),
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
