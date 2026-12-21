import 'package:imei_hub/features/auth/domain/person_details.dart';

/// The message a merchant application opens the team's chat with: what is asked, then one line per detail, as typed.
String merchantMessage(PersonDetails details, {required String email, required String countryName}) => [
  'Hello, I would like to open a merchant account.',
  'First name: ${details.firstName.trim()}',
  'Last name: ${details.lastName.trim()}',
  'Email address: ${email.trim()}',
  'Phone number: ${details.phone.trim()}',
  'Country: $countryName',
].join('\n');
