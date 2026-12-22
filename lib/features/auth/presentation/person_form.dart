import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// The boxes of a [PersonDetails]: first and last name, country and phone number. Choosing a country also gives an
/// empty phone box its calling code.
class PersonBoxes extends ConsumerStatefulWidget {
  const PersonBoxes({
    required this.details,
    required this.onChanged,
    super.key,
    this.errors = const {},
    this.attempt = 0,
    this.enabled = true,
    this.focus = const {},
    this.email,
  });

  /// The names the API gives to the boxes, in the order they are drawn.
  static const names = ['firstName', 'lastName', 'country', 'phone'];

  final PersonDetails details;
  final ValueChanged<PersonDetails> onChanged;

  /// What is wrong, by the name of the box.
  final Map<String, String> errors;
  final int attempt;

  /// False while the form is sent: the boxes keep their look and take no change.
  final bool enabled;

  /// By the name of the box, for a form that leads to the first wrong one.
  final Map<String, FocusNode> focus;

  /// The box for the address, which stands between the names and the country.
  final Widget? email;

  @override
  ConsumerState<PersonBoxes> createState() => _PersonBoxesState();
}

class _PersonBoxesState extends ConsumerState<PersonBoxes> {
  late final _firstName = TextEditingController(text: widget.details.firstName);
  late final _lastName = TextEditingController(text: widget.details.lastName);

  @override
  void didUpdateWidget(PersonBoxes old) {
    super.didUpdateWidget(old);
    final PersonDetails(:firstName, :lastName) = widget.details;
    if (_firstName.text != firstName) _firstName.text = firstName;
    if (_lastName.text != lastName) _lastName.text = lastName;
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  Widget _name(String box, String label, TextEditingController controller, String autofill) => AppField(
    label: label,
    controller: controller,
    focus: widget.focus[box],
    error: widget.errors[box],
    attempt: widget.attempt,
    keyboard: TextInputType.name,
    capitals: TextCapitalization.words,
    action: TextInputAction.next,
    autofill: [autofill],
    onChanged: (_) => widget.onChanged(widget.details.copyWith(firstName: _firstName.text, lastName: _lastName.text)),
  );

  @override
  Widget build(BuildContext context) {
    final PersonBoxes(:details, :errors, :attempt, :onChanged) = widget;
    final names = [
      _name('firstName', 'First name', _firstName, AutofillHints.givenName),
      _name('lastName', 'Last name', _lastName, AutofillHints.familyName),
    ];
    return IgnorePointer(
      ignoring: !widget.enabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (context.largeText)
            ...names
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [for (final name in names) Expanded(child: name)],
            ),
          ?widget.email,
          Focus(
            focusNode: widget.focus['country'],
            skipTraversal: true,
            includeSemantics: false,
            child: CountryField(
              country: details.country,
              offered: ref.watch(offeredCountriesProvider).value,
              error: errors['country'],
              attempt: attempt,
              onChanged: (code) => onChanged(details.choosingCountry(code)),
            ),
          ),
          PhoneField(
            value: details.phone,
            country: details.country,
            focus: widget.focus['phone'],
            error: errors['phone'],
            attempt: attempt,
            onChanged: (phone) => onChanged(details.copyWith(phone: phone)),
          ),
        ],
      ),
    );
  }
}
