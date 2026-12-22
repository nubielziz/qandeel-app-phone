import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pop_in.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/money/money.dart';

/// The six boxes of a code from an authenticator app, with "Paste the code" under them. The digits come from a `Keypad` of the
/// page, so no keyboard covers it.
class CodeBoxes extends StatefulWidget {
  const CodeBoxes({required this.code, required this.onPaste, super.key, this.error, this.attempt = 0});

  static const length = 6;

  final String code;

  /// Gets the six digits of the clipboard.
  final ValueChanged<String> onPaste;

  /// What is wrong, as a sentence. The boxes shake once.
  final String? error;
  final int attempt;

  /// [code] with one more digit; a full code takes none.
  static String typed(String code, String digit) => code.length < length ? code + digit : code;

  static String deleted(String code) => code.isEmpty ? code : code.substring(0, code.length - 1);

  /// The code in a copied text such as "Your code is 123 456". Digits that belong to a longer number are none.
  static String? codeIn(String text) {
    final found = RegExp(r'(?<!\d)(\d{3})[\s-]?(\d{3})(?!\d)').firstMatch(latinDigits(text));
    return found == null ? null : found.group(1)! + found.group(2)!;
  }

  @override
  State<CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<CodeBoxes> {
  static const _length = CodeBoxes.length;

  /// The clipboard held no code. It is said until something changes.
  bool _nothing = false;

  @override
  void didUpdateWidget(CodeBoxes old) {
    super.didUpdateWidget(old);
    if (widget.code != old.code || widget.error != old.error || widget.attempt != old.attempt) _nothing = false;
  }

  Future<void> _paste() async {
    final code = CodeBoxes.codeIn((await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '');
    if (!mounted) return;
    setState(() => _nothing = code == null);
    code == null ? Haptics.refusal() : widget.onPaste(code);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final CodeBoxes(:code, :error, :attempt) = widget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Shake(
          signal: error == null ? null : (error, attempt),
          child: Semantics(
            container: true,
            // In the name and not as its value: Android reads a live part again only when its name changed.
            label: '$_length-digit code, ${code.isEmpty ? 'empty' : code.split('').join(' ')}',
            liveRegion: true,
            excludeSemantics: true,
            child: Row(
              spacing: 8,
              children: [for (var place = 0; place < _length; place++) Expanded(child: _box(context, colors, place))],
            ),
          ),
        ),
        Remark(
          error: error ?? (_nothing ? 'There is no 6-digit code to paste.' : null),
          padding: const EdgeInsets.only(top: 9),
        ),
        const SizedBox(height: 8),
        Pressable(
          onTap: _paste,
          radius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(LucideIcons.clipboardList, size: 17, color: colors.accentInk),
                const SizedBox(width: 7),
                Flexible(
                  child: Text('Paste the code', style: AppType.smallStrong.copyWith(color: colors.accentInk)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _box(BuildContext context, AppColors colors, int place) {
    final CodeBoxes(:code, :error) = widget;
    final current = place == code.length;
    final digit = place < code.length ? code[place] : null;
    return AnimatedContainer(
      duration: context.motion(Motion.touch),
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colors.over, borderRadius: BorderRadius.circular(16)),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: error != null
              ? colors.danger
              : current
              ? colors.radio
              : colors.control,
          width: error != null || current ? 2 : 1,
        ),
      ),
      child: digit == null
          ? null
          : PopIn(
              key: ValueKey(digit),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  digit,
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                  style: AppType.codeDigit.tabular.copyWith(color: colors.ink),
                ),
              ),
            ),
    );
  }
}
