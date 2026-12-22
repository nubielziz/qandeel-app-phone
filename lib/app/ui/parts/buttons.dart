import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// What a button is for. [stage] and [stageQuiet] stand on the dark stage.
enum ButtonKind { primary, outline, danger, text, stage, stageQuiet }

/// A button with a text. While [busy], a small ring takes the place of the text and the button keeps its size.
class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    required this.onTap,
    super.key,
    this.icon,
    this.after,
    this.kind = ButtonKind.primary,
    this.busy = false,
    this.small = false,
    this.large = false,
    this.height,
    this.corners,
    this.style,
    this.color,
  });

  /// The buttons of the Welcome screen are a little higher.
  static const tall = 54.0;

  final String label;

  /// Null while the button cannot be used.
  final VoidCallback? onTap;
  final LucideIcon? icon;

  /// An icon behind the text, for a button that leads to the next step.
  final LucideIcon? after;
  final ButtonKind kind;

  /// The request of this button is on its way. The button then takes no second tap.
  final bool busy;

  /// Beside a text or inside a card.
  final bool small;

  /// The one that pays.
  final bool large;
  final double? height;

  /// Other corners and another text, for the lighter buttons on the heads of the home and the account page.
  final double? corners;
  final TextStyle? style;

  /// Another colour for the words of a text button.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = kind == ButtonKind.text;
    final (least, round, words, sign) = switch (this) {
      _ when large => (56.0, 18.0, AppType.buttonLarge, 20.0),
      _ when small || text => (48.0, 12.0, AppType.buttonSmall, 17.0),
      _ => (52.0, 16.0, AppType.button, 20.0),
    };
    final (ground, ink, line) = switch (kind) {
      ButtonKind.primary => (colors.primary, AppColors.onPrimary, _none),
      ButtonKind.outline => (colors.outline, colors.ink, colors.lineStrong),
      ButtonKind.danger => (colors.dangerSoft, colors.danger, _none),
      ButtonKind.text => (_none, color ?? colors.accentInk, _none),
      ButtonKind.stage => (colors.stageButton, colors.onStageButton, _none),
      ButtonKind.stageQuiet => (AppColors.stageQuiet, AppColors.onStage, _none),
    };
    final corners = BorderRadius.circular(this.corners ?? round);
    return Pressable(
      onTap: onTap,
      busy: busy,
      radius: corners,
      label: busy ? busyLabel(label) : null,
      child: Between(
        on: onTap == null && !busy,
        builder: (context, off, _) {
          final shownInk = Color.lerp(ink, colors.disabledInk, off)!;
          return Container(
            constraints: BoxConstraints(minHeight: height ?? least),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              color: text ? null : Color.lerp(ground, colors.disabled, off),
              borderRadius: corners,
              border: text ? null : Border.all(color: Color.lerp(line, colors.disabledLine, off)!),
            ),
            child: _Busy(
              busy: busy,
              color: shownInk,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon case final icon?) ...[
                    // Another icon is news, for example the check of something that was copied.
                    DrawnIcon(icon, size: sign, stroke: 2.2, color: shownInk, first: false),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: (style ?? words).copyWith(color: shownInk),
                    ),
                  ),
                  if (after case final after?) ...[
                    const SizedBox(width: 8),
                    AppIcon(after, size: 18, stroke: 2.2, color: shownInk),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static const _none = Color(0x00000000);
}

/// What a screen reader says of a button whose request is on its way.
String busyLabel(String label) => '$label, in progress';

/// Changes a label for a small ring and back. The ring waits a moment, so a fast answer does not flicker.
class _Busy extends StatefulWidget {
  const _Busy({required this.busy, required this.color, required this.child});

  final bool busy;
  final Color color;
  final Widget child;

  @override
  State<_Busy> createState() => _BusyState();
}

class _BusyState extends State<_Busy> {
  Timer? _patience;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    if (widget.busy) _wait();
  }

  @override
  void didUpdateWidget(_Busy old) {
    super.didUpdateWidget(old);
    if (old.busy == widget.busy) return;
    _patience?.cancel();
    widget.busy ? _wait() : _shown = false;
  }

  void _wait() => _patience = Timer(Motion.patience, () => setState(() => _shown = true));

  @override
  void dispose() {
    _patience?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      AnimatedOpacity(opacity: _shown ? 0 : 1, duration: context.motion(Motion.exit), child: widget.child),
      Positioned.fill(
        child: OverflowBox(
          maxHeight: double.infinity,
          child: AnimatedSwitcher(
            duration: context.motion(Motion.exit),
            // Without a key Flutter takes both for the same child, and the spinner would not fade.
            child: _shown ? OrbitSpinner(key: const ValueKey('spinner'), color: widget.color) : const SizedBox.shrink(),
          ),
        ),
      ),
    ],
  );
}

/// An icon that is a button, 48 dp wide and high.
class AppIconButton extends StatelessWidget {
  const AppIconButton(
    this.icon, {
    required this.label,
    required this.onTap,
    super.key,
    this.size = 22,
    this.color,
    this.ground,
  });

  final LucideIcon icon;

  /// What it does, for screen readers.
  final String label;
  final VoidCallback? onTap;
  final double size;
  final Color? color;

  /// The circle behind the icon, where it lies on a picture.
  final Color? ground;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: label,
    radius: BorderRadius.circular(24),
    child: SizedBox.square(
      dimension: 48,
      child: DecoratedBox(
        decoration: BoxDecoration(color: ground, shape: BoxShape.circle),
        child: Center(
          child: AppIcon(icon, size: size, color: color),
        ),
      ),
    ),
  );
}

/// A few words that lead somewhere, with an arrow or another icon behind them.
class LinkButton extends StatelessWidget {
  const LinkButton(this.label, {required this.onTap, super.key, this.icon, this.style, this.color, this.iconSize = 15});

  final String label;
  final VoidCallback? onTap;
  final LucideIcon? icon;
  final TextStyle? style;
  final Color? color;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.colors.accentInk;
    return Pressable(
      onTap: onTap,
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(label, style: (style ?? AppType.smallStrong).copyWith(color: ink)),
            ),
            if (icon case final icon?) ...[const SizedBox(width: 5), AppIcon(icon, size: iconSize, color: ink)],
          ],
        ),
      ),
    );
  }
}
