import 'package:flutter/services.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// The name over a field. What may stay empty says so in a quieter ink.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.label, {super.key, this.optional = false});

  final String label;
  final bool optional;

  /// The same words for a screen reader.
  static String words(String label, {required bool optional}) => optional ? '$label (optional)' : label;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: label,
      children: [
        if (optional)
          TextSpan(
            text: ' (optional)',
            style: AppType.smallMedium.copyWith(color: context.colors.inkFaint),
          ),
      ],
    ),
    style: AppType.smallStrong,
  );
}

/// The eye that shows and hides a password, or [several] that share it.
class SecretEye extends StatelessWidget {
  const SecretEye({required this.shown, required this.onTap, super.key, this.several = false});

  final bool shown;
  final bool several;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppIconButton(
    shown ? LucideIcons.eyeOff : LucideIcons.eye,
    label: '${shown ? 'Hide' : 'Show'} the ${several ? 'passwords' : 'password'}',
    size: 19,
    color: context.colors.inkSoft,
    onTap: onTap,
  );
}

/// A text field with its name above it and its problem under it.
class AppField extends StatefulWidget {
  const AppField({
    required this.controller,
    super.key,
    this.label,
    this.optional = false,
    this.name,
    this.hint,
    this.icon,
    this.start,
    this.focus,
    this.error,
    this.attempt = 0,
    this.note,
    this.secret = false,
    this.shown,
    this.enabled = true,
    this.lines = 1,
    this.keyboard,
    this.action,
    this.capitals = TextCapitalization.none,
    this.autofill,
    this.formatters,
    this.onChanged,
    this.onSubmitted,
    this.end,
    this.style = AppType.input,
  }) : assert(label != null || name != null, 'A field needs a name for screen readers');

  final TextEditingController controller;

  /// The name shown above the field.
  final String? label;

  /// Whether it may stay empty, which its [label] says.
  final bool optional;

  /// The name for screen readers when none is shown, as in a search bar.
  final String? name;
  final String? hint;
  final LucideIcon? icon;

  /// A button at the start of the field, in place of [icon]. It keeps its own distance to the edge.
  final Widget? start;
  final FocusNode? focus;

  /// What is wrong, as a sentence. It opens under the field, which shakes once.
  final String? error;

  /// Counts the tries to send: the same problem after another try shakes the field again.
  final int attempt;

  /// A hint that stays under the field while nothing is wrong.
  final String? note;

  /// A password: hidden, with an eye to show it.
  final bool secret;

  /// Whether a [secret] text is shown, where several boxes share one eye. Such a box has none of its own: the page keeps what is
  /// shown and gives one of the boxes a [SecretEye] as its [end].
  final bool? shown;
  final bool enabled;
  final int lines;
  final TextInputType? keyboard;
  final TextInputAction? action;
  final TextCapitalization capitals;
  final Iterable<String>? autofill;
  final List<TextInputFormatter>? formatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// A button or a unit at the end of the field.
  final Widget? end;

  /// For an amount or for numbers that are read digit by digit.
  final TextStyle style;

  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  FocusNode? _own;
  bool _shown = false;

  FocusNode get _focus => widget.focus ?? (_own ??= FocusNode());

  /// Opens the keyboard too when the field still has the focus and only the keyboard was closed.
  void _type() => _focus.context?.findAncestorStateOfType<EditableTextState>()?.requestKeyboard();

  /// A button beside the text only helps to type it, so the keyboard's "next" goes past it to the next box.
  static Widget _beside(Widget button) => ExcludeFocusTraversal(child: button);

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final error = widget.error;
    final style = widget.style;
    final several = widget.lines > 1;
    final enabled = widget.enabled;
    final quietInk = enabled ? colors.inkFaint : colors.disabledInk;
    final end = widget.secret && widget.shown == null
        ? SecretEye(shown: _shown, onTap: () => setState(() => _shown = !_shown))
        : widget.end;
    return Shake(
      signal: error == null ? null : (error, widget.attempt),
      // Where two boxes stand side by side, what is wrong is read after the box it belongs to.
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.label case final label?) ...[
              ExcludeSemantics(child: FieldLabel(label, optional: widget.optional)),
              const SizedBox(height: 7),
            ],
            GestureDetector(
              // The icon and the margins belong to the field.
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: enabled ? _type : null,
              child: ListenableBuilder(
                listenable: _focus,
                builder: (context, child) => Between(
                  on: _focus.hasFocus,
                  duration: Motion.touch,
                  builder: (context, focused, child) => Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    padding: EdgeInsets.fromLTRB(widget.start == null ? 15 : 1, 1, end == null ? 15 : 3, 1),
                    decoration: BoxDecoration(
                      color: enabled ? colors.over : colors.disabled,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    // In front, where a thicker line moves nothing.
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: switch (error) {
                          _ when !enabled => colors.disabledLine,
                          null => Color.lerp(colors.control, colors.primary, focused)!,
                          _ => colors.danger,
                        },
                        width: error != null ? 2 : 1 + focused,
                      ),
                    ),
                    child: child,
                  ),
                  child: child,
                ),
                child: Row(
                  crossAxisAlignment: several ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                  children: [
                    if (widget.start case final start?) _beside(start),
                    if (widget.icon case final icon?) ...[
                      Padding(
                        padding: EdgeInsets.only(top: several ? 15 : 0),
                        child: AppIcon(icon, size: 19, color: quietInk),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: Semantics(
                          label: [
                            FieldLabel.words(widget.label ?? widget.name!, optional: widget.optional),
                            ?error,
                          ].join(', '),
                          child: TextField(
                            controller: widget.controller,
                            focusNode: _focus,
                            enabled: enabled,
                            style: style.copyWith(color: enabled ? colors.ink : colors.disabledInk),
                            cursorWidth: 2,
                            obscureText: widget.secret && !(widget.shown ?? _shown),
                            enableSuggestions: !widget.secret,
                            autocorrect: false,
                            maxLines: widget.lines,
                            minLines: several ? widget.lines : null,
                            keyboardType: widget.keyboard,
                            textInputAction: widget.action,
                            textCapitalization: widget.capitals,
                            autofillHints: enabled ? widget.autofill : null,
                            inputFormatters: widget.formatters,
                            onChanged: widget.onChanged,
                            onSubmitted: widget.onSubmitted,
                            decoration: InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 13),
                              hintText: widget.hint,
                              hintStyle: style.copyWith(color: quietInk),
                              hintMaxLines: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (end != null) _beside(end),
                  ],
                ),
              ),
            ),
            Remark(error: error, note: widget.note, padding: const EdgeInsets.only(top: 7)),
          ],
        ),
      ),
    );
  }
}

/// A field that is not typed into: a tap opens the choice of its value.
class ChoiceField extends StatelessWidget {
  const ChoiceField({
    required this.label,
    required this.value,
    required this.onTap,
    super.key,
    this.optional = false,
    this.hint = 'Choose',
    this.leading,
    this.error,
    this.attempt = 0,
    this.note,
  });

  final String label;
  final bool optional;

  /// Null while nothing is chosen: the [hint] stands there then.
  final String? value;
  final String hint;
  final Widget? leading;

  /// Null while it cannot be changed.
  final VoidCallback? onTap;
  final String? error;
  final int attempt;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onTap != null;
    final corners = BorderRadius.circular(14);
    return Shake(
      signal: error == null ? null : (error, attempt),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: FieldLabel(label, optional: optional)),
          const SizedBox(height: 7),
          Pressable(
            onTap: onTap,
            radius: corners,
            label: [FieldLabel.words(label, optional: optional), value ?? hint, ?error].join(', '),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: enabled ? colors.over : colors.disabled, borderRadius: corners),
              foregroundDecoration: BoxDecoration(
                borderRadius: corners,
                border: Border.all(
                  color: !enabled
                      ? colors.disabledLine
                      : error == null
                      ? colors.control
                      : colors.danger,
                  width: error == null ? 1 : 2,
                ),
              ),
              child: Row(
                children: [
                  if (leading case final leading?) ...[leading, const SizedBox(width: 10)],
                  Expanded(
                    child: Text(
                      value ?? hint,
                      style: AppType.input.copyWith(
                        color: !enabled
                            ? colors.disabledInk
                            : value == null
                            ? colors.inkFaint
                            : colors.ink,
                      ),
                    ),
                  ),
                  if (enabled) AppIcon(LucideIcons.chevronDown, size: 19, color: colors.inkSoft),
                ],
              ),
            ),
          ),
          Remark(error: error, note: note, padding: const EdgeInsets.only(top: 7)),
        ],
      ),
    );
  }
}
