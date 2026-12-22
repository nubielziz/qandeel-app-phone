import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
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
    required this.boxes,
    required this.onChanged,
    super.key,
    this.spacing = 14,
    this.email,
    this.endsForm = false,
  });

  final PersonDetails details;

  /// Has these boxes by the names of the API: `firstName`, `lastName`, `country` and `phone`.
  final FormBoxes boxes;
  final ValueChanged<PersonDetails> onChanged;
  final double spacing;

  /// The box for the address, which stands between the names and the country.
  final Widget? email;

  /// Whether the phone number is the last thing to type.
  final bool endsForm;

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

  void _change(String box, PersonDetails details) {
    widget.boxes.changed(box);
    widget.onChanged(details);
  }

  Widget _name(String box, String label, TextEditingController controller, String autofill) => widget.boxes.box(
    box,
    AppField(
      label: label,
      controller: controller,
      focus: widget.boxes.focusOf(box),
      error: widget.boxes[box],
      attempt: widget.boxes.attempt,
      keyboard: TextInputType.name,
      capitals: TextCapitalization.words,
      action: TextInputAction.next,
      autofill: [autofill],
      onChanged: (_) => _change(box, widget.details.copyWith(firstName: _firstName.text, lastName: _lastName.text)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final PersonBoxes(:details, :boxes) = widget;
    final names = [
      _name('firstName', 'First name', _firstName, AutofillHints.givenName),
      _name('lastName', 'Last name', _lastName, AutofillHints.familyName),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: widget.spacing,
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
        boxes.box(
          'country',
          CountryField(
            country: details.country,
            offered: ref.watch(offeredCountriesProvider).value,
            error: boxes['country'],
            attempt: boxes.attempt,
            onChanged: (code) => _change('country', details.choosingCountry(code)),
          ),
        ),
        boxes.box(
          'phone',
          PhoneField(
            value: details.phone,
            country: details.country,
            focus: boxes.focusOf('phone'),
            error: boxes['phone'],
            attempt: boxes.attempt,
            action: widget.endsForm ? TextInputAction.done : TextInputAction.next,
            onChanged: (phone) => _change('phone', details.copyWith(phone: phone)),
          ),
        ),
      ],
    );
  }
}
