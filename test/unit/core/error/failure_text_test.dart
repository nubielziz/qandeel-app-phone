import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';

const _general = 'Something went wrong. Please try again.';

String textOf(String code, {Duration? retryAfter}) =>
    failureText(ApiFailure(status: 409, code: code, retryAfter: retryAfter));

String fieldOf(String code, [String message = 'English from the API']) =>
    fieldText(FieldFailure(field: 'inputs.code', code: code, message: message));

/// Every `code` a problem of the contract can carry, read from the fixtures of the routes.
Set<String> _contractCodes() {
  final codes = <String>{};
  void walk(Object? node) {
    if (node is Map<String, Object?>) {
      if (node['properties'] case {'status': _, 'code': final Map<String, Object?> code}) {
        codes.addAll([...?(code['enum'] as List<Object?>?), ?code['const']].cast<String>());
      }
      node.values.forEach(walk);
    } else if (node is List<Object?>) {
      node.forEach(walk);
    }
  }

  for (final file in Directory('test/contract/fixtures').listSync().whereType<File>()) {
    final fixture = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    walk(fixture['responses']);
  }
  return codes;
}

/// The values of `ApiCodes`, read from its source so that a new one cannot be forgotten here.
Set<String> _decidedCodes() {
  final source = File('lib/core/error/failure.dart').readAsStringSync();
  final body = source.substring(source.indexOf('abstract final class ApiCodes'));
  return {for (final match in RegExp("static const \\w+ = '([A-Z_]+)';").allMatches(body)) match.group(1)!};
}

/// The codes of the app's own checks, read from the sources of the whole app.
Set<String> _checkCodes() => {
  for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
    if (file.path.endsWith('.dart'))
      for (final match in RegExp(r"FieldIssue\(\s*'([A-Za-z_]+)'").allMatches(file.readAsStringSync())) match.group(1)!,
};

void main() {
  group('every code has its own sentence', () {
    test('the codes of the contract', () {
      final codes = _contractCodes();
      expect(codes, containsAll(['UNAUTHORIZED', 'PRICE_CHANGED', 'WALLET_FROZEN']));
      expect([
        for (final code in codes)
          if (textOf(code) == _general) code,
      ], isEmpty);
    });

    test('the codes the app decides by', () {
      final codes = _decidedCodes();
      expect(codes, containsAll([ApiCodes.unauthorized, ApiCodes.payloadTooLarge]));
      expect([
        for (final code in codes)
          if (textOf(code) == _general) code,
      ], isEmpty);
    });

    test('the codes of the checks in the app', () {
      final codes = _checkCodes();
      expect(codes, containsAll(['required', 'phone_shape', 'password_length']));
      expect([
        for (final code in codes)
          if (issueText(code) == 'Check this field.') code,
      ], isEmpty);
    });

    test('an unknown code gets the general sentence', () {
      expect(textOf('SOMETHING_NEW'), _general);
      expect(textOf('HTTP_502'), _general);
      expect(failureText(const ApiFailure(status: 409, code: 'SOMETHING_NEW', detail: 'Raw text')), _general);
    });
  });

  group('failureText', () {
    test('keeps the wallet refusals apart', () {
      expect(textOf('WALLET_FROZEN'), contains('on hold'));
      expect(textOf('WALLET_FROZEN'), isNot(textOf('WALLET_DISABLED')));
    });

    test('words the idempotency refusals for any request', () {
      expect(textOf('IDEMPOTENCY_IN_PROGRESS'), 'Your request is still being processed. Wait a moment.');
      expect(textOf('IDEMPOTENCY_KEY_REUSED'), 'This request changed while it was being sent. Try again.');
    });

    test('has a sentence for each failure of the app itself', () {
      final sentences = {
        const NetworkFailure(): 'Could not reach the server. Check your connection and try again.',
        const NetworkFailure(timedOut: true): 'Could not reach the server. Check your connection and try again.',
        const InvalidResponseFailure(): 'The server sent an unexpected answer. Try again in a moment.',
        const HumanCheckFailure(reason: 'closed'): 'The anti-bot check failed. Try again.',
        const ValidationFailure([]): 'Some fields need your attention.',
        const CancelledFailure(): 'The request was cancelled.',
      };
      sentences.forEach((failure, sentence) => expect(failureText(failure), sentence));
    });

    test('never asks to reload a page', () {
      for (final code in [..._contractCodes(), ..._decidedCodes(), 'BAD_REQUEST']) {
        expect(textOf(code), isNot(matches(RegExp('reload|refresh|the page', caseSensitive: false))), reason: code);
      }
    });

    test('gives the wait in seconds below two minutes', () {
      String wait(Duration retryAfter) => textOf('RATE_LIMITED', retryAfter: retryAfter);
      expect(wait(const Duration(seconds: 42)), 'Too many attempts. Please wait and try again. Try again in 42 s.');
      expect(wait(const Duration(seconds: 119)), endsWith('Try again in 119 s.'));
      expect(wait(const Duration(milliseconds: 1200)), endsWith('Try again in 2 s.'));
    });

    test('gives the wait in minutes from two minutes on, rounded up', () {
      String wait(int seconds) => textOf('RATE_LIMITED', retryAfter: Duration(seconds: seconds));
      expect(wait(120), endsWith('Try again in about 2 min.'));
      expect(wait(900), 'Too many attempts. Please wait and try again. Try again in about 15 min.');
      expect(wait(901), endsWith('about 16 min.'));
    });

    test('adds no wait without a Retry-After or on another code', () {
      const limited = 'Too many attempts. Please wait and try again.';
      expect(textOf('RATE_LIMITED'), limited);
      expect(textOf('RATE_LIMITED', retryAfter: Duration.zero), limited);
      expect(textOf('CONFLICT', retryAfter: const Duration(minutes: 15)), 'This changed in the meantime. Try again.');
    });
  });

  group('fieldText', () {
    test('words the top-up and upload codes', () {
      for (final code in ['fee', 'daily_count', 'daily_amount', 'max_balance', 'type']) {
        expect(fieldOf(code), isNot('Check this field.'), reason: code);
      }
      expect(fieldOf('max_balance'), contains('store balance'));
    });

    test('words the checked field types as the API does, in either case', () {
      const sentences = {
        'too_many_imeis': 'Enter at most 30 IMEIs.',
        'invalid_imeisv': 'This IMEISV is not valid: it must be 16 digits.',
        'invalid_serial': 'This serial number is not valid: 5 to 30 letters and digits.',
        'invalid_iccid': 'This ICCID is not valid: 18 to 22 digits, starting with 89.',
        'invalid_eid': 'This EID is not valid: it must be 32 digits.',
        'invalid_meid': 'This MEID is not valid: 14 hexadecimal characters (0-9, A-F), or 18 digits.',
        'invalid_ecid': 'This ECID is not valid: 8 to 16 hexadecimal characters, or up to 20 digits.',
        'invalid_mac_address': 'This MAC address is not valid: 12 hexadecimal characters, like AA:BB:CC:DD:EE:FF.',
        'invalid_mi_lock_code': 'This Mi lock code is not valid: 6 to 64 letters, digits and dashes.',
        'invalid_box_sn': 'This box serial number is not valid: 4 to 32 letters, digits and dashes.',
      };
      sentences.forEach((code, sentence) {
        expect(fieldOf(code), sentence);
        expect(fieldOf(code.toUpperCase()), sentence);
      });
    });

    test('takes the exact case first', () {
      expect(fieldOf('INVALID_IMEI'), 'Enter a valid 15-digit IMEI (the last digit is a check digit).');
      expect(fieldOf('invalid_imei'), fieldOf('INVALID_IMEI'));
      expect(fieldOf('invalid_password'), 'The current password is not correct.');
    });

    test('names the line of a list from the message', () {
      expect(
        fieldOf('invalid_imei', 'Line 3 is not a valid IMEI.'),
        'Line 3 is not a valid IMEI: each line must be 15 digits with a correct check digit.',
      );
      expect(
        fieldOf('duplicate_imei', 'Line 12 repeats an IMEI of this list.'),
        'Line 12 repeats an IMEI of this list.',
      );
      expect(fieldOf('INVALID_IMEI', 'Line 2 is wrong'), startsWith('Line 2 is not a valid IMEI'));
    });

    test('keeps the plain sentence when no line is named', () {
      expect(fieldOf('duplicate_imei'), 'An IMEI of this list appears more than once.');
      expect(fieldOf('duplicate_imei', 'The line 3 is wrong'), 'An IMEI of this list appears more than once.');
      expect(fieldOf('invalid_serial', 'Line 2 is wrong'), fieldOf('invalid_serial'));
    });

    test('an unknown code asks to check the field', () {
      expect(fieldOf('brand_new'), 'Check this field.');
    });
  });

  group('issueText', () {
    test('has a sentence for every code of the app checks', () {
      const codes = [
        'required',
        'imei_length',
        'imei_checksum',
        'pattern',
        'too_long',
        'not_a_number',
        'invalid_option',
        'name_length',
        'names_together',
        'email_shape',
        'phone_shape',
        'country_choice',
        'password_length',
        'password_variety',
        'too_many_imeis',
        'duplicate_imei',
        'invalid_imei',
        'invalid_imeisv',
        'invalid_serial',
        'invalid_iccid',
        'invalid_eid',
        'invalid_meid',
        'invalid_ecid',
        'invalid_mac_address',
        'invalid_mi_lock_code',
        'invalid_box_sn',
      ];
      expect([
        for (final code in codes)
          if (issueText(code) == 'Check this field.') code,
      ], isEmpty);
    });

    test('takes the line of a list', () {
      expect(issueText('duplicate_imei', line: 2), 'Line 2 repeats an IMEI of this list.');
      expect(issueText('invalid_imei', line: 7), startsWith('Line 7 is not a valid IMEI'));
      expect(issueText('imei_length'), 'An IMEI has 15 digits.');
    });
  });

  test('failureReference names the request when there is one', () {
    expect(failureReference(const ApiFailure(status: 500, code: 'INTERNAL_ERROR', requestId: 'r-1')), 'Reference: r-1');
    expect(failureReference(const InvalidResponseFailure(requestId: 'r-2')), 'Reference: r-2');
    expect(failureReference(const ApiFailure(status: 500, code: 'INTERNAL_ERROR')), isNull);
    expect(failureReference(const InvalidResponseFailure()), isNull);
    expect(failureReference(const NetworkFailure()), isNull);
  });
}
