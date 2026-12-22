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

/// A text field with its name above it and its problem under it.
class AppField extends StatefulWidget {
  const AppField({
    required this.controller,
    super.key,
    this.label,
    this.name,
    this.hint,
    this.icon,
    this.start,
    this.focus,
    this.error,
    this.attempt = 0,
    this.note,
    this.secret = false,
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
    this.tabular = false,
  }) : assert(label != null || name != null, 'A field needs a name for screen readers');

  final TextEditingController controller;

  /// The name shown above the field.
  final String? label;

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

  /// For numbers that are read digit by digit.
  final bool tabular;

  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  FocusNode? _own;
  bool _shown = false;

  FocusNode get _focus => widget.focus ?? (_own ??= FocusNode());

  /// Opens the keyboard too when the field still has the focus and only the keyboard was closed.
  void _type() => _focus.context?.findAncestorStateOfType<EditableTextState>()?.requestKeyboard();

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final error = widget.error;
    final style = widget.tabular ? AppType.input.tabular : AppType.input;
    final several = widget.lines > 1;
    final enabled = widget.enabled;
    final quietInk = enabled ? colors.inkFaint : colors.disabledInk;
    return Shake(
      signal: error == null ? null : (error, widget.attempt),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.label case final label?) ...[
            ExcludeSemantics(child: Text(label, style: AppType.smallStrong)),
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
                  padding: EdgeInsets.fromLTRB(
                    widget.start == null ? 15 : 1,
                    1,
                    widget.secret || widget.end != null ? 3 : 15,
                    1,
                  ),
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
                  ?widget.start,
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
                        label: [widget.label ?? widget.name, ?error].join(', '),
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _focus,
                          enabled: enabled,
                          style: style.copyWith(color: enabled ? colors.ink : colors.disabledInk),
                          cursorWidth: 2,
                          obscureText: widget.secret && !_shown,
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
                  if (widget.secret)
                    AppIconButton(
                      _shown ? LucideIcons.eyeOff : LucideIcons.eye,
                      label: _shown ? 'Hide the password' : 'Show the password',
                      size: 19,
                      color: colors.inkFaint,
                      onTap: () => setState(() => _shown = !_shown),
                    )
                  else
                    ?widget.end,
                ],
              ),
            ),
          ),
          Remark(error: error, note: widget.note, padding: const EdgeInsets.only(top: 7)),
        ],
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
    this.hint = 'Choose',
    this.leading,
    this.error,
    this.attempt = 0,
    this.note,
  });

  final String label;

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
          ExcludeSemantics(child: Text(label, style: AppType.smallStrong)),
          const SizedBox(height: 7),
          Pressable(
            onTap: onTap,
            radius: corners,
            label: [label, value ?? hint, ?error].join(', '),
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
