import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/country_sheet.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/format/phone/country_search.dart';
import 'package:imei_hub/core/format/phone/phone_number.dart';

/// The country of a form. It opens the list of the countries that can be chosen.
class CountryField extends StatelessWidget {
  const CountryField({
    required this.country,
    required this.offered,
    required this.onChanged,
    super.key,
    this.label = 'Country',
    this.hint = 'Select your country',
    this.error,
    this.attempt = 0,
    this.note,
    this.enabled = true,
  });

  /// ISO 3166-1 alpha-2, or empty while none is chosen.
  final String country;

  /// Null while the list is still being read.
  final List<Country>? offered;
  final ValueChanged<String> onChanged;
  final String label;
  final String hint;
  final String? error;
  final int attempt;
  final String? note;
  final bool enabled;

  @override
  Widget build(BuildContext context) => ChoiceField(
    label: label,
    hint: hint,
    value: country.isEmpty ? null : countryName(country),
    leading: Flag(country),
    error: error,
    attempt: attempt,
    note: note,
    onTap: enabled && offered != null
        ? () async {
            FocusManager.instance.primaryFocus?.unfocus();
            final chosen = await showCountrySheet(context, countries: offered!, chosen: country);
            if (chosen != null) onChanged(chosen);
          }
        : null,
  );
}

/// A telephone number: its country stands at the start, the rest is typed.
///
/// [value] is the whole number with its calling code, as the forms of the app keep it. A number typed or pasted with a calling
/// code moves the flag by itself; one without a code stays as it is until a country is chosen.
class PhoneField extends StatefulWidget {
  const PhoneField({
    required this.value,
    required this.onChanged,
    super.key,
    this.country,
    this.label = 'Phone number',
    this.focus,
    this.error,
    this.attempt = 0,
    this.note,
    this.enabled = true,
    this.action = TextInputAction.next,
    this.onSubmitted,
  });

  final String value;
  final ValueChanged<String> onChanged;

  /// The country of the form: it decides between countries that share a calling code.
  final String? country;
  final String label;
  final FocusNode? focus;
  final String? error;
  final int attempt;
  final String? note;
  final bool enabled;
  final TextInputAction action;
  final ValueChanged<String>? onSubmitted;

  /// The number of [value] without the calling code of [country], written as it was typed.
  static String nationalPart(String value, String country) {
    var left = dialLabel(country)!.replaceAll(RegExp(r'\D'), '').length;
    if (value.trimLeft().startsWith('00')) left += 2;
    var end = 0;
    while (end < value.length && left > 0) {
      if (RegExp(r'\d').hasMatch(value[end])) left--;
      end++;
    }
    return value.substring(end).trimLeft();
  }

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  final _number = TextEditingController();
  String? _country;

  /// What the form got last. The same value coming back is no reason to touch what is being typed.
  String? _sent;

  @override
  void initState() {
    super.initState();
    _read(widget.value);
  }

  @override
  void didUpdateWidget(PhoneField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && widget.value != _sent) _read(widget.value);
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  /// Shows a whole number: the country at the start, the rest in the box.
  void _read(String value) {
    _country = phoneCountry(value, hint: _country ?? widget.country);
    _show(_country == null ? value : PhoneField.nationalPart(value, _country!));
  }

  void _show(String text) {
    if (_number.text == text) return;
    _number.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _type(String text) {
    final country = _country;
    // A pasted number brings its own country.
    final whole = internationalDigits(text) != null || country == null ? text : withCountry(text, country);
    final next = phoneCountry(whole, hint: country ?? widget.country);
    setState(() {
      if (next != country || internationalDigits(text) != null) _read(whole);
      _send(whole);
    });
  }

  void _send(String value) {
    _sent = value;
    widget.onChanged(value);
  }

  Future<void> _choose() async {
    final chosen = await showCountrySheet(context, countries: dialCountries, chosen: _country);
    if (chosen == null || !mounted) return;
    final whole = _country == null ? _number.text : withCountry(_number.text, _country!);
    final next = withCountry(whole, chosen);
    setState(() {
      _country = chosen;
      _show(PhoneField.nationalPart(next, chosen));
      _send(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dial = _country == null ? null : dialLabel(_country!);
    return AppField(
      label: widget.label,
      controller: _number,
      focus: widget.focus,
      error: widget.error,
      attempt: widget.attempt,
      note: widget.note,
      enabled: widget.enabled,
      keyboard: TextInputType.phone,
      action: widget.action,
      autofill: const [AutofillHints.telephoneNumber],
      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[\p{Nd}+\s().-]', unicode: true))],
      hint: switch (_country) {
        'JO' => '7 9000 0000',
        null => '+962 7 9000 0000',
        _ => null,
      },
      tabular: true,
      onChanged: _type,
      onSubmitted: widget.onSubmitted,
      start: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Pressable(
            onTap: widget.enabled ? _choose : null,
            radius: BorderRadius.circular(13),
            label: dial == null ? 'Choose the calling code' : 'Calling code $dial, ${countryName(_country!)}',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flag(_country),
                    if (dial != null) ...[
                      const SizedBox(width: 7),
                      Text(
                        dial,
                        style: AppType.input.tabular.copyWith(
                          fontWeight: FontWeight.w600,
                          color: widget.enabled ? colors.ink : colors.disabledInk,
                        ),
                      ),
                    ],
                    const SizedBox(width: 5),
                    AppIcon(LucideIcons.chevronDown, size: 16, color: colors.inkSoft),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 26, color: colors.lineStrong),
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}
