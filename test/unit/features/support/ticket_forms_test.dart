import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

const _token = 'T7kq2Zp9Xw4Ld1Hn6Rb3Yc';

GuestTicketForm _guest({String email = 'guest@example.com', String order = '', String name = ''}) =>
    GuestTicketForm(email: email, name: name, subject: 'A question', message: 'Hello', order: order);

List<(String, String)> _problems(List<FieldFailure> failures) => [
  for (final failure in failures) (failure.field, failure.code),
];

void main() {
  group('the order box', () {
    test('takes the token out of a pasted address', () {
      expect(orderTokenFrom('https://shop.example/en/account/orders/t_abc123'), 't_abc123');
      expect(orderTokenFrom('  http://localhost:5175/en/account/orders/t_abc123?x=1#top '), 't_abc123');
      expect(orderTokenFrom('/en/track/t_abc123'), 't_abc123');
      expect(orderTokenFrom('https://shop.example/track/t_3622k612620000000000?x=1'), 't_3622k612620000000000');
    });

    test('keeps a bare token, and decodes what an address encodes', () {
      expect(orderTokenFrom('  $_token '), _token);
      expect(orderTokenFrom('https://shop.example/account/orders/a%2Fb'), 'a/b');
      expect(orderTokenFrom('https://shop.example/account/orders/a%zz'), 'a%zz');
      expect(orderTokenFrom(''), '');
    });
  });

  group('the form of a guest', () {
    test('asks for an email, subject and message', () {
      expect(_problems(const GuestTicketForm().check()), [
        ('email', 'required'),
        ('subject', 'required'),
        ('message', 'required'),
      ]);
      expect(_problems(_guest(email: 'nobody').check()), [('email', 'email_shape')]);
      expect(_guest().check(), isEmpty);
    });

    test('needs no email when it names an order, but a typed one must be an address', () {
      expect(_guest(email: '', order: _token).check(), isEmpty);
      expect(_problems(_guest(email: 'nobody', order: _token).check()), [('email', 'email_shape')]);
    });

    test('refuses an order token of the wrong length as a link it cannot find', () {
      for (final order in ['abc', 'x' * 129]) {
        expect(_problems(_guest(order: order).check()), [('orderToken', 'order_link')]);
      }
      expect(_guest(order: 'x' * 16).check(), isEmpty);
      expect(_guest(order: 'x' * 128).check(), isEmpty);
      expect(issueText('order_link'), 'We could not find an order for this link. Check it or leave it empty.');
    });

    test('keeps every text within what the API takes', () {
      final long = GuestTicketForm(
        email: '${'a' * 250}@example.com',
        name: 'n' * 101,
        subject: 's' * 151,
        message: 'm' * 4001,
      );
      expect(_problems(long.check()), [
        ('email', 'too_long'),
        ('name', 'too_long'),
        ('subject', 'too_long'),
        ('message', 'too_long'),
      ]);
      expect(
        GuestTicketForm(
          email: 'a@example.com',
          name: 'n' * 100,
          subject: ' ${'s' * 150} ',
          message: 'm' * 4000,
        ).check(),
        isEmpty,
      );
    });

    test('does not show what was typed when it is printed', () {
      expect('${_guest(order: _token)}', isNot(anyOf(contains(_token), contains('guest@example.com'))));
    });
  });

  group('the form of an account', () {
    test('needs a subject and a message, unless the message comes with a file', () {
      const form = AccountTicketForm(subject: 'A question');
      expect(_problems(form.check(hasFiles: false)), [('message', 'required')]);
      expect(form.check(hasFiles: true), isEmpty);
      expect(_problems(const AccountTicketForm(message: 'Hello').check(hasFiles: true)), [('subject', 'required')]);
      expect(_problems(AccountTicketForm(subject: 'A', message: 'm' * 4001).check(hasFiles: true)), [
        ('message', 'too_long'),
      ]);
    });

    test('counts an order chosen in advance only when it can be chosen', () {
      const form = AccountTicketForm(orderId: 7);
      expect(form.chosenOrderId, isNull);
      expect(form.copyWith(orderChoices: {3, 7}).chosenOrderId, 7);
      expect(form.copyWith(orderChoices: {3}).chosenOrderId, isNull);
    });
  });

  test('the refusals of a new ticket speak of the form', () {
    final limited = newTicketFailure(
      const ApiFailure(status: 429, code: 'RATE_LIMITED', retryAfter: Duration(minutes: 30)),
    );
    expect(failureText(limited), 'You have sent several tickets in the last hour. Please wait before sending another.');

    final refused = newTicketFailure(
      const ApiFailure(
        status: 422,
        code: 'VALIDATION_FAILED',
        fields: [FieldFailure(field: 'orderToken', code: 'unknown_order')],
      ),
    );
    expect(
      fieldText((refused as ApiFailure).field('orderToken')!),
      'We could not find an order for this link. Check it or leave it empty.',
    );

    const other = ApiFailure(status: 500, code: 'INTERNAL_ERROR');
    expect(newTicketFailure(other), same(other));
    expect(newTicketFailure(const NetworkFailure()), const NetworkFailure());
  });

  test('the order of a ticket is named as its account names it', () {
    expect(ticketOrder(const TicketById(3), 12), (reference: '#12', page: const AppDestination.order('12')));
    expect(ticketOrder(const TicketByToken('t'), 12), (reference: 'SF-12', page: null));
    expect(ticketOrder(const TicketById(3), null), isNull);
  });
}
