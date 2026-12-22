import 'package:flutter/services.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/account/domain/security.dart';
import 'package:material_ui/material_ui.dart';

/// A page that sends a code of the authenticator app: the field for it stands where [builder] puts it, the button at the bottom.
class TwoFactorForm extends StatefulWidget {
  const TwoFactorForm({
    required this.button,
    required this.note,
    required this.busy,
    required this.failure,
    required this.onSend,
    required this.builder,
    super.key,
    this.bar,
    this.kind = ButtonKind.primary,
    this.hasButton = true,
  });

  /// The name of the page, whether it is on or off.
  static const title = 'Two-step verification';

  final Widget? bar;

  /// The words of the button that sends the code.
  final String button;
  final ButtonKind kind;

  /// The small print under the button.
  final String note;

  /// Whether a code is on its way.
  final bool busy;

  /// Why the last code was refused: under the boxes when it is about the code itself, else over the button.
  final Failure? failure;
  final ValueChanged<String> onSend;

  /// False while there is nothing to send a code for.
  final bool hasButton;

  /// What scrolls.
  final Widget Function(BuildContext context, Widget codeField) builder;

  @override
  State<TwoFactorForm> createState() => _TwoFactorFormState();
}

class _TwoFactorFormState extends State<TwoFactorForm> {
  static const _digits = 6;
  static const _box = 'code';

  final _code = _CodeController();
  final _boxes = FormBoxes(const [_box]);

  bool get _isWhole => _code.text.length == _digits;

  @override
  void didUpdateWidget(TwoFactorForm old) {
    super.didUpdateWidget(old);
    if (identical(old.failure, widget.failure)) return;
    _boxes.follow(widget.failure);
    // A refused code never works later.
    if (_boxes[_box] != null) _code.clear();
  }

  void _send() {
    if (_isWhole && !widget.busy) widget.onSend(_code.text);
  }

  @override
  void dispose() {
    _code.dispose();
    _boxes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.builder(
      context,
      _boxes.box(
        _box,
        _CodeField(
          controller: _code,
          focus: _boxes.focusOf(_box),
          error: _boxes[_box],
          attempt: _boxes.attempt,
          onChanged: () => setState(() => _boxes.changed(_box)),
          onSubmitted: _send,
        ),
      ),
    );
    return AppPage(
      bar: widget.bar,
      child: widget.hasButton
          ? FormFrame(
              padding: EdgeInsets.zero,
              refusal: Refusal.of(_boxes.refusal),
              button: AppButton(widget.button, kind: widget.kind, busy: widget.busy, onTap: _isWhole ? _send : null),
              last: Text(widget.note),
              child: content,
            )
          : SingleChildScrollView(child: content),
    );
  }
}

/// Six boxes over one text field, so that the keyboard, pasting and a password manager work as everywhere.
class _CodeField extends StatelessWidget {
  const _CodeField({
    required this.controller,
    required this.focus,
    required this.error,
    required this.attempt,
    required this.onChanged,
    required this.onSubmitted,
  });

  static const _length = _TwoFactorFormState._digits;
  static const _height = 56.0;
  static const _name = '$_length-digit code';

  /// One for every build: with a new one the field would open its menu anew each time.
  static final _noHandles = _NoHandles();

  final _CodeController controller;
  final FocusNode focus;
  final String? error;
  final int attempt;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  /// Keeps the digits of what is typed or pasted. A whole code that is pasted takes the place of what was there.
  static TextEditingValue _onlyDigits(TextEditingValue before, TextEditingValue now) {
    final digits = normalizeCode(now.text).replaceAll(RegExp(r'\D'), '');
    final pasted = digits.length - before.text.length >= _length;
    return TextEditingValue(
      text: digits.length <= _length
          ? digits
          : pasted
          ? digits.substring(digits.length - _length)
          : digits.substring(0, _length),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Shake(
      signal: error == null ? null : (error, attempt),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ExcludeSemantics(child: Text(_name, style: AppType.smallStrong)),
          const SizedBox(height: 8),
          SizedBox(
            height: _height,
            child: Stack(
              children: [
                ExcludeSemantics(
                  child: Row(
                    spacing: 8,
                    children: [for (var place = 0; place < _length; place++) Expanded(child: _box(context, place))],
                  ),
                ),
                Positioned.fill(
                  child: MediaQuery.withNoTextScaling(
                    child: Semantics(
                      label: [_name, ?error].join(', '),
                      child: TextField(
                        controller: controller,
                        focusNode: focus,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [TextInputFormatter.withFunction(_onlyDigits)],
                        onChanged: (_) => onChanged(),
                        onSubmitted: (_) => onSubmitted(),
                        // The boxes show the digits and the place of the next one.
                        style: AppType.input.copyWith(color: Colors.transparent),
                        showCursor: false,
                        selectionControls: _noHandles,
                        magnifierConfiguration: TextMagnifierConfiguration.disabled,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 17),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Remark(error: error, note: 'The code changes every 30 seconds.', padding: const EdgeInsets.only(top: 8)),
        ],
      ),
    );
  }

  Widget _box(BuildContext context, int place) {
    final colors = context.colors;
    final code = controller.text;
    final next = place == code.length;
    return AnimatedContainer(
      duration: context.motion(Motion.touch),
      height: _height,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colors.over, borderRadius: BorderRadius.circular(14)),
      // In front, where a thicker line moves nothing.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: error != null
              ? colors.danger
              : next
              ? colors.primary
              : colors.control,
          width: error != null || next ? 2 : 1,
        ),
      ),
      child: place < code.length
          ? Text(
              code[place],
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
              style: AppType.title.tabular,
            )
          : null,
    );
  }
}

/// Digits come and go only at the end, as the boxes show them.
final class _CodeController extends TextEditingController {
  @override
  set value(TextEditingValue now) =>
      super.value = now.copyWith(selection: TextSelection.collapsed(offset: now.text.length));
}

/// A handle would hang under a text nobody sees. A long press still offers to paste.
final class _NoHandles extends EmptyTextSelectionControls with TextSelectionHandleControls {}
