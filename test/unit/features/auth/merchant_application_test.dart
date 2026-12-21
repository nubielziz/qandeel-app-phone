import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/merchant_application.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';

import '../../../support/test_app.dart';

const good = PersonDetails(firstName: ' Sam ', lastName: 'Hamdan', country: 'GB', phone: '+44 20 7946 0000');

TestApp _app({Map<String, String> environment = const {}}) {
  final app = TestApp(environment: environment);
  app.api.example('GET', '/store/v1/config');
  return app;
}

Future<ActionState<bool>> _apply(TestApp app, PersonDetails details, {String email = 'sam@example.com'}) async {
  app.watch(merchantApplicationProvider);
  await app.container.read(merchantApplicationProvider.notifier).submit(details, email: email);
  return app.container.read(merchantApplicationProvider);
}

void main() {
  test('writes what is asked, then one line per detail', () {
    expect(
      merchantMessage(good, email: ' sam@example.com ', countryName: 'United Kingdom'),
      'Hello, I would like to open a merchant account.\n'
      'First name: Sam\n'
      'Last name: Hamdan\n'
      'Email address: sam@example.com\n'
      'Phone number: +44 20 7946 0000\n'
      'Country: United Kingdom',
    );
  });

  test('opens the chat of the team with the details and the country by name, and sends nothing to the API', () async {
    final app = _app();
    final state = await _apply(app, good);
    expect((state as ActionDone<bool>).value, isTrue);
    final link = app.launcher.outside.single;
    expect('${link.origin}${link.path}', 'https://wa.me/201234567890');
    expect(link.queryParameters['text'], contains('Country: United Kingdom'));
    expect(link.queryParameters['text'], contains('Email address: sam@example.com'));
    expect(app.api.requests.map((r) => r.path), ['/store/v1/config']);
    expect(app.container.read(merchantWhatsAppProvider)?.display, '+20 12 3456 7890');
  });

  test('opens nothing while a detail is wrong', () async {
    final app = _app();
    final state = await _apply(app, good.copyWith(country: 'FR'), email: 'sam');
    final failure = state.failure! as ValidationFailure;
    expect(failure.fields.map((f) => '${f.field}:${f.code}'), ['email:email_shape', 'country:country_choice']);
    expect(app.launcher.outside, isEmpty);
  });

  test('says so when WhatsApp did not open', () async {
    final app = _app();
    app.launcher.succeeds = false;
    expect((await _apply(app, good) as ActionDone<bool>).value, isFalse);
  });

  test('has no application without a usable number', () async {
    final app = _app(environment: {'MERCHANT_WHATSAPP': 'soon'});
    expect(app.container.read(merchantWhatsAppProvider), isNull);
    expect((await _apply(app, good) as ActionDone<bool>).value, isFalse);
    expect(app.launcher.outside, isEmpty);
  });
}
