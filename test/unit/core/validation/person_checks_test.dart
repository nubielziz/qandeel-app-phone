import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/core/validation/person_checks.dart';

void main() {
  const required = FieldIssue('required');

  group('a name', () {
    test('is sent trimmed and without invisible direction marks, in any script', () {
      expect(cleanName(' \u200fSam\u200e '), 'Sam');
      expect(cleanName('\u202bSam\u202c Ali\u061c'), 'Sam Ali');
      expect(cleanName('\u2066\u0633\u0627\u0645\u064a\u2069'), '\u0633\u0627\u0645\u064a');
    });

    test('is required, also when it holds only marks', () {
      for (final typed in ['', '  ', '\u200e\u200f']) {
        expect(checkName(typed), required, reason: typed);
      }
    });

    test('is at most 60 characters, counted as code points', () {
      expect(checkName(' ${'A' * 60} '), isNull);
      expect(checkName('A' * 61), const FieldIssue('name_length'));
      expect(checkName('\u{1F600}' * 60), isNull);
      expect(checkName('${'\u{1F600}' * 60}x'), const FieldIssue('name_length'));
    });

    test('joined with the other is at most 120 long', () {
      expect(checkNamesTogether('A' * 60, 'B' * 59), isNull);
      expect(checkNamesTogether('A' * 60, 'B' * 60), const FieldIssue('names_together'));
      expect(checkNamesTogether(' ${'A' * 60}\u200f', 'B' * 59), isNull);
    });

    test('counts the joined name in UTF-16 units, as the API does', () {
      expect(checkNamesTogether('\u{1F600}' * 31, '\u{1F600}' * 31), const FieldIssue('names_together'));
    });

    test('says nothing about the pair while one of them has its own problem', () {
      expect(checkNamesTogether('', 'B' * 60), isNull);
      expect(checkNamesTogether('A' * 61, 'B' * 60), isNull);
      expect(checkNamesTogether('A' * 60, 'B' * 61), isNull);
    });
  });

  test('an email needs both sides of one @ and no space', () {
    expect(checkEmail('  sam@example.com '), isNull);
    expect(checkEmail('   '), required);
    for (final typed in ['sam', 'sam@', '@example.com', 'sam @example.com', 'a@b@c']) {
      expect(checkEmail(typed), const FieldIssue('email_shape'), reason: typed);
    }
  });

  group('a password', () {
    const length = FieldIssue('password_length');
    const variety = FieldIssue('password_variety');

    test('is required', () {
      expect(checkPassword(''), required);
    });

    test('has 10 to 128 characters, counted as code points', () {
      expect(checkPassword('abcdefghi'), length);
      expect(checkPassword('abcdefghij'), isNull);
      expect(checkPassword('${'abcde' * 25}abc'), isNull);
      expect(checkPassword('${'abcde' * 25}abcd'), length);
      expect(checkPassword('\u{1F600}abcd\u{1F601}'), length);
      expect(checkPassword('\u{1F600}' * 124 + 'abcd'), isNull);
    });

    test('has at least 5 different characters', () {
      expect(checkPassword('abababababab'), variety);
      expect(checkPassword('abcdabcdabcd'), variety);
      expect(checkPassword('abcdeabcde'), isNull);
    });

    test('says each rule on its own', () {
      expect(passwordRules(''), (hasLength: false, hasVariety: false));
      expect(passwordRules('abcde'), (hasLength: false, hasVariety: true));
      expect(passwordRules('ababababab'), (hasLength: true, hasVariety: false));
      expect(passwordRules('abcdeabcde'), (hasLength: true, hasVariety: true));
    });

    test('is not trimmed: spaces count', () {
      expect(checkPassword('         a'), variety);
      expect(checkPassword('ab cd ef gh'), isNull);
    });
  });
}
