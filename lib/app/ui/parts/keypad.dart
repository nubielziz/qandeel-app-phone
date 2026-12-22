import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/money/money.dart';

/// The number pad of the amount and of the two-step code. It takes the height it is given.
/// A hardware keyboard types here as well.
class Keypad extends StatelessWidget {
  const Keypad({required this.onDigit, required this.onDelete, super.key, this.onPoint, this.keyHeight = 68});

  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;

  /// The decimal point; without it the place stays empty.
  final VoidCallback? onPoint;
  final double keyHeight;

  static const _gap = 8.0;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      onDelete();
      return KeyEventResult.handled;
    }
    final typed = latinDigits(event.character ?? '');
    if (RegExp(r'^\d$').hasMatch(typed)) {
      onDigit(typed);
      return KeyEventResult.handled;
    }
    final point = onPoint;
    if (point == null || (typed != '.' && typed != ',')) return KeyEventResult.ignored;
    point();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: _onKey,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ]) ...[
          _row([for (final digit in row) _digit(digit)]),
          const SizedBox(height: _gap),
        ],
        _row([
          if (onPoint case final onPoint?)
            _Key(height: keyHeight, onTap: onPoint, label: 'Decimal point', child: const _KeyText('.'))
          else
            SizedBox(height: keyHeight),
          _digit('0'),
          _Key(height: keyHeight, onTap: onDelete, label: 'Delete', child: const AppIcon(LucideIcons.delete)),
        ]),
      ],
    ),
  );

  Widget _digit(String digit) => _Key(height: keyHeight, onTap: () => onDigit(digit), child: _KeyText(digit));

  Widget _row(List<Widget> keys) => Row(
    children: [
      for (final (index, key) in keys.indexed) ...[if (index > 0) const SizedBox(width: _gap), Expanded(child: key)],
    ],
  );
}

class _KeyText extends StatelessWidget {
  const _KeyText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5), style: AppType.key);
}

class _Key extends StatelessWidget {
  const _Key({required this.height, required this.onTap, required this.child, this.label});

  final double height;
  final VoidCallback onTap;
  final Widget child;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(24);
    return Pressable(
      onTap: onTap,
      label: label,
      radius: corners,
      child: Container(
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.over,
          borderRadius: corners,
          boxShadow: [BoxShadow(color: colors.line, spreadRadius: 1)],
        ),
        child: child,
      ),
    );
  }
}
