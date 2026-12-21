import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/account/domain/preferences_form.dart';
import 'package:imei_hub/features/account/domain/profile_form.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';

import 'account_samples.dart';

void main() {
  group('a retail profile', () {
    final saved = account(name: 'Amal Haddad', phone: '+962 79 000 0000', country: 'JO');
    final started = ProfileForm.of(saved);
    ProfileChanges changes({String name = 'Amal Haddad', String phone = '+962 79 000 0000', String country = 'JO'}) =>
        ProfileForm.retail(name: name, phone: phone, country: country).changesFrom(started);

    test('starts with what the account holds, and padding is no change', () {
      expect(started.changesFrom(started).isEmpty, isTrue);
      expect(changes(name: '  Amal Haddad ', phone: ' +962 79 000 0000 ').isEmpty, isTrue);
    });

    test('sends only the changed keys, trimmed', () {
      expect(
        changes(name: '  Amal Said ', phone: '+962 79 111 2222'),
        const ProfileChanges(name: 'Amal Said', phone: '+962 79 111 2222'),
      );
      expect(changes(country: 'GB'), const ProfileChanges(country: 'GB'));
    });

    test('clears the phone when the box is empty or holds only a calling code', () {
      expect(changes(phone: '   '), const ProfileChanges(phone: ''));
      expect(changes(phone: '+1 242 '), const ProfileChanges(phone: ''));
      final without = ProfileForm.of(account(phone: '', country: 'JO'));
      expect(const ProfileForm.retail(name: 'Amal', phone: '+962 ', country: 'JO').changesFrom(without).phone, isNull);
    });

    test('never removes a country, and sends the first one', () {
      expect(changes(country: '').isEmpty, isTrue);
      final none = ProfileForm.of(account(country: ''));
      expect(const ProfileForm.retail(name: 'Amal', phone: '', country: 'DE').changesFrom(none).country, 'DE');
    });

    test('takes a name of 2 to 120 characters and a phone of at most 40', () {
      Map<String, FieldIssue> problems({String name = 'Amal Haddad', String phone = '+962 79 000 0000'}) {
        final form = ProfileForm.retail(name: name, phone: phone, country: 'JO');
        return form.problems(form.changesFrom(started));
      }

      expect(problems(name: 'A'), {'name': const FieldIssue('full_name_length')});
      expect(problems(name: ''), {'name': const FieldIssue('full_name_length')});
      expect(problems(name: 'A' * 121), {'name': const FieldIssue('full_name_length')});
      expect(problems(name: 'Al'), isEmpty);
      expect(problems(name: 'A' * 120, phone: '1' * 40), isEmpty);
      expect(problems(phone: '1' * 41), {'phone': const FieldIssue('too_long')});
    });
  });

  group('a merchant profile', () {
    final saved = account(family: AccountFamily.client, name: 'Zain Hub', country: 'JO', address: '12 Rainbow St ');
    final started = ProfileForm.of(saved) as MerchantProfileForm;

    test('sends the changed keys only, and an emptied text as an empty one', () {
      expect(started.changesFrom(started).isEmpty, isTrue);
      expect(
        started.copyWith(company: ' Zain Co ', address: '', taxId: ' TX-4455 ').changesFrom(started),
        const ProfileChanges(company: 'Zain Co', address: '', taxId: 'TX-4455'),
      );
    });

    test('needs a name and keeps each text within its length', () {
      final empty = started.copyWith(name: '  ', company: 'C');
      expect(empty.problems(empty.changesFrom(started)), {'name': const FieldIssue('required')});
      final long = started.copyWith(
        name: 'n' * 121,
        company: 'c' * 161,
        phone: '1' * 41,
        address: 'a' * 301,
        taxId: 't' * 41,
      );
      expect(long.problems(long.changesFrom(started)).keys, ['name', 'phone', 'company', 'address', 'taxId']);
      final full = started.copyWith(
        name: 'n' * 120,
        company: 'c' * 160,
        phone: '1' * 40,
        address: 'a' * 300,
        taxId: 't' * 40,
      );
      expect(full.problems(full.changesFrom(started)), isEmpty);
    });
  });

  group('preferences', () {
    final offered = [
      for (final code in ['USD', 'GBP']) shopCurrency(code),
    ];
    PreferencesForm start(AccountProfile profile) => PreferencesForm.of(profile, offered: offered, shown: 'USD');

    test('start with the currency of the account while the shop offers it, else the one that shows', () {
      expect(start(account(currency: 'GBP')).currency, 'GBP');
      expect(start(account(currency: 'JPY')).currency, 'USD');
      expect(start(account()).currency, 'USD');
    });

    test('send only what differs', () {
      const saved = PreferencesForm(currency: 'USD', marketingOptIn: true);
      expect(saved.changesFrom(saved).isEmpty, isTrue);
      expect(saved.copyWith(currency: 'GBP').changesFrom(saved), const ProfileChanges(currency: 'GBP'));
      expect(saved.copyWith(marketingOptIn: false).changesFrom(saved), const ProfileChanges(marketingOptIn: false));
    });
  });
}
