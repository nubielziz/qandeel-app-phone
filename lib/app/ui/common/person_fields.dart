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
import 'package:imei_hub/core/money/money.dart';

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
            if (chosen != null && context.mounted) onChanged(chosen);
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
    this.optional = false,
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
  final bool optional;
  final FocusNode? focus;
  final String? error;
  final int attempt;
  final String? note;
  final bool enabled;
  final TextInputAction action;
  final ValueChanged<String>? onSubmitted;

  /// The number of [value] without the calling code of [country], written as it was typed.
  static String nationalPart(String value, String country) {
    // Read in Latin digits, which keep their places: an Arabic keyboard types others.
    final digits = latinDigits(value);
    var left = dialLabel(country)!.replaceAll(_notDigit, '').length;
    if (digits.replaceAll(_notDigitNorPlus, '').startsWith('00')) left += 2;
    var end = 0;
    while (end < digits.length && left > 0) {
      if (_digit.hasMatch(digits[end])) left--;
      end++;
    }
    return value.substring(end).replaceFirst(_leftover, '');
  }

  static final _digit = RegExp(r'\d');
  static final _notDigit = RegExp(r'\D');
  static final _notDigitNorPlus = RegExp(r'[^\d+]');

  /// What stood between the calling code and the number.
  static final _leftover = RegExp(r'^[\s.)-]+');

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  final _number = TextEditingController();
  FocusNode? _own;

  /// The country whose calling code stands at the start. The code only changes with a whole number or a choice, so nothing that is
  /// typed ever leaves the box.
  String? _country;

  /// The country the digits so far belong to: behind a shared calling code the first ones tell it.
  String? _flag;

  /// What the form got last. The same value coming back is no reason to touch what is being typed.
  String? _sent;

  FocusNode get _focus => widget.focus ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _read(widget.value, [widget.country]);
  }

  @override
  void didUpdateWidget(PhoneField old) {
    super.didUpdateWidget(old);
    final PhoneField(:value, :country) = widget;
    if (value != old.value && value != _sent) {
      // Set back from outside: neither what was typed nor the country that was picked counts any more.
      _sent = null;
      _read(value, [country]);
    } else if (country != null &&
        country != old.country &&
        country != _flag &&
        _countryOf(value, [country]) == country) {
      // The form went from one country to another with the same calling code.
      _read(value, [country]);
    }
  }

  @override
  void dispose() {
    _number.dispose();
    _own?.dispose();
    super.dispose();
  }

  /// The country of a whole number. The first of [hints] that fits decides between countries that share a calling code.
  static String? _countryOf(String value, List<String?> hints) {
    for (final hint in hints) {
      if (hint != null && phoneCountry(value, hint: hint) == hint) return hint;
    }
    return phoneCountry(value);
  }

  /// Shows a whole number: the country at the start, the rest in the box.
  void _read(String value, List<String?> hints) {
    final country = _country = _flag = _countryOf(value, hints);
    _show(country == null ? value : PhoneField.nationalPart(value, country));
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
    if (country == null || internationalDigits(text) != null) {
      // A number typed or pasted with a calling code brings its own country.
      setState(() => _read(text, [_flag, widget.country]));
      _send(text);
    } else {
      final whole = withCountry(text, country);
      setState(() => _flag = _countryOf(whole, [country]));
      _send(whole);
    }
  }

  void _send(String value) {
    _sent = value;
    widget.onChanged(value);
  }

  Future<void> _choose() async {
    final chosen = await showCountrySheet(context, countries: dialCountries, chosen: _flag);
    if (chosen == null || !mounted) return;
    final country = _country;
    final whole = withCountry(country == null ? _number.text : withCountry(_number.text, country), chosen);
    setState(() {
      _country = _flag = chosen;
      _show(PhoneField.nationalPart(whole, chosen));
    });
    _send(whole);
    // The number is what comes next.
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dial = _country == null ? null : dialLabel(_country!);
    return AppField(
      label: widget.label,
      optional: widget.optional,
      controller: _number,
      focus: _focus,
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
      style: AppType.input.tabular,
      onChanged: _type,
      onSubmitted: widget.onSubmitted,
      start: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Pressable(
            onTap: widget.enabled ? _choose : null,
            radius: BorderRadius.circular(13),
            label: dial == null ? 'Choose the calling code' : 'Calling code $dial, ${countryName(_flag!)}',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flag(_flag),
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
