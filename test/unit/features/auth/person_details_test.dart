import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';

const offered = [Country('GB', 'United Kingdom'), Country('JO', 'Jordan'), Country('US', 'United States')];
const good = PersonDetails(firstName: 'Sam', lastName: 'Hamdan', country: 'JO', phone: '+962 79 123 4567');

Map<String, String> wrong(PersonDetails details, {String? email, String? password}) => {
  for (final failure in checkDetails(details, offered, email: email, password: password)) failure.field: failure.code,
};

void main() {
  group('checkDetails', () {
    test('finds nothing wrong with good details', () {
      expect(wrong(good, email: ' sam@example.com ', password: 'Orchard-Lantern-8841'), isEmpty);
    });

    test('lists every wrong box in the order the boxes are drawn', () {
      final failures = checkDetails(
        const PersonDetails(firstName: ' '),
        offered,
        email: '',
        password: '',
      );
      expect(failures.map((f) => '${f.field}:${f.code}'), [
        'firstName:required',
        'lastName:required',
        'email:required',
        'country:country_choice',
        'phone:required',
        'password:required',
      ]);
    });

    test('has no email or password box to check when the form has none', () {
      expect(wrong(const PersonDetails()).keys, ['firstName', 'lastName', 'country', 'phone']);
    });

    test('allows a name of 60 characters, counted in code points, once trimmed and without direction marks', () {
      final sixty = 'a' * 60;
      expect(wrong(good.copyWith(firstName: ' \u200f$sixty\u200e ')), isEmpty);
      expect(wrong(good.copyWith(firstName: '${sixty}a')), {'firstName': 'name_length'});
      // 60 characters of two UTF-16 units each are still one name of 60; only both names together count units.
      expect(wrong(good.copyWith(firstName: '\u{1F600}' * 60), password: 'Orchard-Lantern-8841'), {
        'lastName': 'names_together',
      });
      expect(wrong(good.copyWith(firstName: '\u200e\u200f')), {'firstName': 'required'});
    });

    test('refuses the last name when both together are longer than 120, unless a name is already wrong', () {
      Map<String, String> account(String first, String last) => wrong(
        good.copyWith(firstName: first, lastName: last),
        password: 'Orchard-Lantern-8841',
      );
      expect(account('A' * 60, 'B' * 60), {'lastName': 'names_together'});
      expect(account('A' * 60, 'B' * 59), isEmpty);
      expect(account('A' * 61, 'B' * 60), {'firstName': 'name_length'});
      // Without a password no account is named.
      expect(wrong(good.copyWith(firstName: 'A' * 60, lastName: 'B' * 60)), isEmpty);
    });

    test('checks the address, the phone and the password', () {
      expect(wrong(good, email: 'a@b@c'), {'email': 'email_shape'});
      expect(wrong(good.copyWith(phone: '12345')), {'phone': 'phone_shape'});
      expect(wrong(good, password: 'short'), {'password': 'password_length'});
      expect(wrong(good, password: 'abababababab'), {'password': 'password_variety'});
    });

    test('counts a phone box that holds only a calling code as empty', () {
      for (final phone in ['+962 ', '+962', '+', '+1 242 ']) {
        expect(wrong(good.copyWith(phone: phone)), {'phone': 'required'}, reason: phone);
      }
    });

    test('takes only an offered country, by its code', () {
      expect(wrong(good.copyWith(country: 'FR')), {'country': 'country_choice'});
      expect(wrong(good.copyWith(country: 'jo')), {'country': 'country_choice'});
    });
  });

  test('cleans the names and the phone, and leaves the country as chosen', () {
    const typed = PersonDetails(
      firstName: '\u200fSam\u200e ',
      lastName: ' Hamdan',
      country: 'JO',
      phone: ' +\u0669\u0666\u0662 (79) \u0661\u0662\u0663-\u0664\u0665\u0666\u0667 ',
    );
    expect(
      typed.cleaned,
      const PersonDetails(firstName: 'Sam', lastName: 'Hamdan', country: 'JO', phone: '+962791234567'),
    );
  });

  test('choosing a country writes its calling code only into a phone box without a number', () {
    expect(const PersonDetails().choosingCountry('JO'), const PersonDetails(country: 'JO', phone: '+962 '));
    expect(const PersonDetails(phone: '+962 ').choosingCountry('GB').phone, '+44 ');
    expect(good.choosingCountry('US'), good.copyWith(country: 'US'));
    expect(const PersonDetails(phone: '0791234567').choosingCountry('JO').phone, '0791234567');
    // A country without a calling code writes nothing.
    expect(const PersonDetails().choosingCountry('AQ').phone, '');
  });

  test('drops a country that is not offered', () {
    expect(good.offeredIn(offered), good);
    expect(good.copyWith(country: 'FR').offeredIn(offered), good.copyWith(country: ''));
  });

  group('inFormWords', () {
    ApiFailure refused(Map<String, String> fields, {int status = 422}) => ApiFailure(
      status: status,
      code: 'VALIDATION_FAILED',
      requestId: 'req-9',
      fields: [for (final entry in fields.entries) FieldFailure(field: entry.key, code: entry.value)],
    );

    List<String> mapped(ApiFailure failure) => [
      for (final field in (inFormWords(failure) as ApiFailure).fields) '${field.field}:${field.code}',
    ];

    test('words the server refusals like the checks of the form, in the order of the boxes', () {
      final failure = refused({
        'body': 'unrecognized_keys',
        'password': 'too_small',
        'phone': 'invalid_format',
        'country': 'unsupported',
        'email': 'invalid_format',
        'lastName': 'too_big',
        'firstName': 'too_small',
      });
      expect(mapped(failure), [
        'firstName:name_length',
        'lastName:name_length',
        'email:email_shape',
        'country:country_choice',
        'phone:phone_shape',
        'password:password_length',
        'body:unrecognized_keys',
      ]);
      expect((inFormWords(failure) as ApiFailure).requestId, 'req-9');
    });

    test('says required for a key that was not sent, and keeps what the password policy says', () {
      expect(mapped(refused({'phone': 'invalid_type', 'email': 'required'})), ['email:required', 'phone:required']);
      expect(mapped(refused({'password': 'invalid_type'})), ['password:required']);
      expect(mapped(refused({'password': 'WEAK_PASSWORD'})), ['password:WEAK_PASSWORD']);
    });

    test('leaves any other failure as it is', () {
      final failure = refused({'email': 'taken'}, status: 409);
      expect(inFormWords(failure), same(failure));
    });
  });
}
