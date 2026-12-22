import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/validation/imei.dart';
import 'package:imei_hub/core/validation/order_field.dart';

/// One box of an order form, as the type of its field asks for it. The value lives in the form's controller: this only shows
/// [value] and tells every change.
class OrderFieldBox extends StatefulWidget {
  const OrderFieldBox({
    required this.field,
    required this.value,
    required this.onChanged,
    super.key,
    this.focus,
    this.error,
    this.attempt = 0,
    this.enabled = true,
  });

  final OrderField field;
  final String value;
  final ValueChanged<String> onChanged;
  final FocusNode? focus;
  final String? error;
  final int attempt;
  final bool enabled;

  @override
  State<OrderFieldBox> createState() => _OrderFieldBoxState();
}

class _OrderFieldBoxState extends State<OrderFieldBox> {
  late final TextEditingController _text = TextEditingController(text: widget.value);
  FocusNode? _own;

  /// A valid IMEI stands in its boxes, until the person wants to type again.
  late bool _boxed = _isImei && isValidImei(widget.value);

  bool get _isImei => widget.field.type == OrderFieldType.imei;

  FocusNode get _focus => widget.focus ?? (_own ??= FocusNode());

  @override
  void didUpdateWidget(OrderFieldBox old) {
    super.didUpdateWidget(old);
    if (widget.value == _text.text) return;
    _text.value = TextEditingValue(
      text: widget.value,
      selection: TextSelection.collapsed(offset: widget.value.length),
    );
    // It came from outside, such as the number of the search.
    _boxed = _isImei && isValidImei(widget.value);
  }

  @override
  void dispose() {
    _text.dispose();
    _own?.dispose();
    super.dispose();
  }

  void _type(String typed) {
    widget.onChanged(typed);
    if (!_isImei || !isValidImei(typed)) return;
    setState(() => _boxed = true);
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _edit() {
    // Else a node that a form had focused already would not open the keyboard.
    _focus.unfocus();
    setState(() => _boxed = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  /// Takes the focus for what cannot be typed into: a form moves it to its first wrong box, which then comes into view.
  Widget _findable(Widget child) => Focus(
    focusNode: _focus,
    skipTraversal: true,
    includeSemantics: false,
    onFocusChange: (focused) {
      if (!focused) return;
      context.findRenderObject()!.showOnScreen(duration: context.motion(Motion.change), curve: Motion.enterCurve);
    },
    child: child,
  );

  Future<void> _choose() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet(
      context,
      title: widget.field.label,
      choices: [
        if (!widget.field.required) (value: '', label: 'None'),
        for (final option in widget.field.options) (value: option, label: option),
      ],
      chosen: widget.value,
    );
    if (chosen != null && mounted) widget.onChanged(chosen);
  }

  /// What to type, in the shop's words.
  String? get _note => switch (widget.field.type) {
    OrderFieldType.imei => 'Dial *#06# on the phone to see it.',
    OrderFieldType.imeiBulk => 'One in each line, $maxImeis at most. ${imeiCount(widget.value)} so far.',
    OrderFieldType.imeisv => '16 digits. Spaces and dashes are removed.',
    OrderFieldType.iccid => '18 to 22 digits, starting with 89. Spaces and dashes are removed.',
    OrderFieldType.eid => '32 digits. Spaces and dashes are removed.',
    OrderFieldType.meid => '14 hexadecimal characters (0-9, A-F), or 18 digits.',
    OrderFieldType.ecid => '8 to 16 hexadecimal characters (0x first is fine), or up to 20 digits.',
    OrderFieldType.macAddress => '12 hexadecimal characters, like AA:BB:CC:DD:EE:FF.',
    OrderFieldType.miLockCode => '6 to 64 letters, digits and dashes.',
    OrderFieldType.boxSn => '4 to 32 letters, digits and dashes. Spaces are removed.',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final OrderFieldBox(:field, :value, :error, :attempt, :enabled) = widget;
    // A list without choices takes any text, as the shop's own check does.
    if (field.type == OrderFieldType.select && field.options.isNotEmpty) {
      return _findable(
        ChoiceField(
          label: field.label,
          optional: !field.required,
          value: value.isEmpty ? null : value,
          error: error,
          attempt: attempt,
          onTap: enabled ? _choose : null,
        ),
      );
    }
    if (_isImei && _boxed && isValidImei(value)) {
      return Shake(signal: error == null ? null : (error, attempt), child: _imei(context));
    }
    final input = field.input;
    return AppField(
      label: field.label,
      optional: !field.required,
      controller: _text,
      focus: _focus,
      error: error,
      attempt: attempt,
      enabled: enabled,
      hint: switch (field.type) {
        OrderFieldType.imei => '15 digits',
        OrderFieldType.serial => 'Serial number',
        _ => null,
      },
      note: _note,
      lines: input.rows,
      keyboard: switch (input.keyboard) {
        FieldKeyboard.digits => TextInputType.number,
        FieldKeyboard.decimal => const TextInputType.numberWithOptions(decimal: true),
        FieldKeyboard.text => input.isArea ? TextInputType.multiline : TextInputType.text,
      },
      action: input.isArea ? TextInputAction.newline : TextInputAction.next,
      capitals: input.capitals ? TextCapitalization.characters : TextCapitalization.none,
      formatters: [LengthLimitingTextInputFormatter(input.maxLength)],
      style: input.keyboard == FieldKeyboard.text ? AppType.input : AppType.input.tabular,
      onChanged: _type,
    );
  }

  Widget _imei(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(widget.field.label, style: AppType.subheading)),
            const SizedBox(width: 8),
            Text(
              widget.field.required ? 'Required' : 'Optional',
              style: AppType.captionStrong.copyWith(color: colors.inkFaint),
            ),
          ],
        ),
        const SizedBox(height: 11),
        _findable(ImeiBoxes(normalizeImei(widget.value), arrives: true)),
        Opening(
          child: widget.error == null
              ? Padding(
                  padding: const EdgeInsets.only(top: 11),
                  child: Row(
                    children: [
                      DrawnIcon(LucideIcons.circleCheck, size: 16, color: colors.success),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('This IMEI is valid.', style: AppType.smallStrong.copyWith(color: colors.success)),
                      ),
                    ],
                  ),
                )
              : null,
        ),
        Remark(error: widget.error, padding: const EdgeInsets.only(top: 9)),
        if (widget.enabled) ...[const SizedBox(height: 13), SoftButton('Edit', icon: LucideIcons.pencil, onTap: _edit)],
      ],
    );
  }
}

/// A quiet blue button inside a card, half as important as the one at the end of the page. It is as wide as the card, or
/// [compact]: as wide as its words.
class SoftButton extends StatelessWidget {
  const SoftButton(this.label, {required this.onTap, super.key, this.icon, this.compact = false});

  final String label;
  final LucideIcon? icon;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(13);
    return Pressable(
      onTap: onTap,
      radius: corners,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 12, vertical: 8),
        decoration: BoxDecoration(color: colors.accentSoft, borderRadius: corners),
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon case final icon?) ...[
              DrawnIcon(icon, size: 17, color: colors.accentInk, first: false),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppType.smallStrong.copyWith(color: colors.accentInk),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lets the person take one of [choices]. Answers its value, or null when the sheet was closed. A long list gets a search.
Future<T?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<({T value, String label})> choices,
  T? chosen,
}) {
  final long = choices.length > 8;
  return showSheet<T>(
    context,
    label: title,
    list: long,
    builder: (context) => long
        ? _LongChoice<T>(title: title, choices: choices, chosen: chosen)
        : SheetMessage(
            title: title,
            actions: [
              RowGroup(
                children: [
                  for (final (:value, :label) in choices)
                    RadioRow(title: label, on: value == chosen, onTap: () => Navigator.pop(context, value)),
                ],
              ),
            ],
          ),
  );
}

class _LongChoice<T> extends StatefulWidget {
  const _LongChoice({required this.title, required this.choices, required this.chosen});

  final String title;
  final List<({T value, String label})> choices;
  final T? chosen;

  @override
  State<_LongChoice<T>> createState() => _LongChoiceState<T>();
}

class _LongChoiceState<T> extends State<_LongChoice<T>> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wanted = _query.text.trim().toLowerCase();
    final rows = widget.choices.where((choice) => choice.label.toLowerCase().contains(wanted)).toList();
    return ListSheet(
      title: widget.title,
      search: SearchBox(controller: _query, hint: 'Search', onChanged: (_) => setState(() {})),
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'Nothing found.',
                  textAlign: TextAlign.center,
                  style: AppType.body.copyWith(color: context.colors.inkSoft),
                ),
              ),
            )
          : ListView.builder(
              // The answers of a search start at their top.
              key: ValueKey(wanted),
              padding: EdgeInsets.fromLTRB(10, 0, 10, ListSheet.endOf(context)),
              itemCount: rows.length,
              itemBuilder: (context, index) => RadioRow(
                title: rows[index].label,
                on: rows[index].value == widget.chosen,
                onTap: () => Navigator.pop(context, rows[index].value),
              ),
            ),
    );
  }
}
