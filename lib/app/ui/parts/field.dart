import 'package:flutter/services.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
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

  Object? get _signal => widget.error == null ? null : (widget.error, widget.attempt);

  @override
  void didUpdateWidget(AppField old) {
    super.didUpdateWidget(old);
    final before = old.error == null ? null : (old.error, old.attempt);
    if (_signal != null && _signal != before) Haptics.refusal();
  }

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
    return Shake(
      signal: _signal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.label case final label?) ...[
            ExcludeSemantics(child: Text(label, style: AppType.smallStrong)),
            const SizedBox(height: 7),
          ],
          ListenableBuilder(
            listenable: _focus,
            builder: (context, child) => Between(
              on: _focus.hasFocus,
              duration: Motion.touch,
              builder: (context, focused, child) => Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: EdgeInsets.only(left: 14, right: widget.secret || widget.end != null ? 2 : 14),
                decoration: BoxDecoration(
                  color: colors.over,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: error != null ? colors.danger : Color.lerp(colors.control, colors.primary, focused)!,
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
                if (widget.icon case final icon?) ...[
                  Padding(
                    padding: EdgeInsets.only(top: several ? 15 : 0),
                    child: AppIcon(icon, size: 19, color: colors.inkFaint),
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
                        enabled: widget.enabled,
                        style: style.copyWith(color: colors.ink),
                        cursorWidth: 2,
                        obscureText: widget.secret && !_shown,
                        enableSuggestions: !widget.secret,
                        autocorrect: false,
                        maxLines: widget.lines,
                        minLines: several ? widget.lines : null,
                        keyboardType: widget.keyboard,
                        textInputAction: widget.action,
                        textCapitalization: widget.capitals,
                        autofillHints: widget.enabled ? widget.autofill : null,
                        inputFormatters: widget.formatters,
                        onChanged: widget.onChanged,
                        onSubmitted: widget.onSubmitted,
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 13),
                          hintText: widget.hint,
                          hintStyle: style.copyWith(color: colors.inkFaint),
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
          Opening(
            child: error == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(error, style: AppType.smallStrong.copyWith(color: colors.danger)),
                    ),
                  ),
          ),
          if (widget.note case final note? when error == null)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(note, style: AppType.small.copyWith(color: colors.inkFaint)),
            ),
        ],
      ),
    );
  }
}
