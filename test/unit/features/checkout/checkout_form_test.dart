import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_controller.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'checkout_fixtures.dart';

const CheckoutStart _start = (slug: slug, quantity: null);

/// A signed-out buyer of a shop that lets guests in.
TestApp _guest({Map<String, Object?>? config, Map<String, Object?>? service}) =>
    checkoutApp(guests: true, config: config, service: service);

extension on TestApp {
  CheckoutFormState get state => container.read(checkoutFormProvider(_start));
  FormReady get form => state as FormReady;
  CheckoutFormController get controller => container.read(checkoutFormProvider(_start).notifier);

  Future<CheckoutFormState> open([CheckoutStart start = _start]) async {
    watch(checkoutFormProvider(start));
    await settle();
    return container.read(checkoutFormProvider(start));
  }

  /// A filled form of a guest.
  Future<void> fill() async {
    controller
      ..setEmail('buyer@example.com')
      ..setCountry('GB')
      ..setInput('imei', imei);
    await settle();
  }

  Future<void> submit() async {
    await controller.submit();
    await settle();
  }

  List<SentRequest> get priceReads => api.sent('GET', serviceRoute);
  List<SentRequest> get created => api.sent('POST', sessions);
}

void main() {
  group('who gets a form', () {
    test('a signed-out visitor signs in first', () async {
      final app = checkoutApp();
      expect(await app.open(), isA<FormSignIn>());
    });

    test('a guest only when the build and the shop both allow it', () async {
      expect(await _guest(config: configJson(guestCheckout: false)).open(), isA<FormSignIn>());
      final state = await _guest().open() as FormReady;
      expect((state.email, state.emailLocked, state.asksCountry, state.country), ('', false, true, ''));
    });

    test('a retail account buys with its own email and country', () async {
      final app = checkoutApp();
      await signInRetail(app);
      final state = await app.open() as FormReady;
      expect((state.email, state.emailLocked), ('daniel.whitmore@example.com', true));
      expect((state.asksCountry, state.country), (false, 'GB'));
      expect(app.priceReads.single.query['buyerCountry'], ['GB']);
    });

    test('a merchant gets its own order form, also for a file service', () async {
      final app = checkoutApp(service: serviceJson({'type': 'file'}));
      await app.signIn(
        AccountFamily.client,
        account: {
          'rank': {'id': 2, 'name': 'Reseller', 'kind': 'merchant', 'discountPercent': '0.0000'},
        },
      );
      expect((await app.open() as FormMerchant).serviceId, 1);
    });

    test('a file service is left to the team and a service that is gone closes', () async {
      final file = checkoutApp(service: serviceJson({'type': 'file'}));
      expect((await file.open() as FormClosed).reason, CheckoutClosedReason.file);
      final gone = _guest();
      await gone.open();
      gone.api.problem('GET', serviceRoute, 404, 'NOT_FOUND');
      gone.controller.setCountry('GB');
      await settle();
      expect((gone.state as FormClosed).reason, CheckoutClosedReason.gone);
    });

    test('a service that cannot be read can be read again', () async {
      final app = TestApp(environment: {'GUEST_CHECKOUT': 'true'});
      app.api.reply('GET', '/store/v1/config', configJson());
      app.api.problem('GET', serviceRoute, 500, 'INTERNAL_ERROR');
      app.api.reply('GET', serviceRoute, serviceJson());
      expect(await app.open(), isA<FormUnavailable>());
      app.controller.retry();
      await settle();
      expect(app.state, isA<FormReady>());
    });
  });

  group('the settings of the shop', () {
    test('that cannot be read are asked for again', () async {
      final app = TestApp(environment: {'GUEST_CHECKOUT': 'true'});
      app.api
        ..problem('GET', '/store/v1/config', 500, 'INTERNAL_ERROR')
        ..reply('GET', '/store/v1/config', configJson())
        ..reply('GET', serviceRoute, serviceJson());
      expect(await app.open(), isA<FormUnavailable>());
      app.controller.retry();
      await settle();
      expect(app.state, isA<FormReady>());
    });
  });

  group('the profile of the account that changed', () {
    final me = contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>;

    /// A retail account of GB; the service is priced by the country asked for.
    Future<TestApp> retail({
      Future<void>? firstPrice,
      ({String field, String code})? refused,
      Map<String, Object?>? config,
      Map<String, Object?> account = const {},
    }) async {
      final app = TestApp(clock: () => beforeExpiry);
      var reads = 0;
      if (refused != null) {
        app.api.problem('POST', sessions, 422, 'VALIDATION_ERROR', errors: [refused]);
      } else {
        app.api.reply('POST', sessions, checkoutJson(), status: 201);
      }
      app.api
        ..reply('GET', '/store/v1/config', config ?? configJson())
        ..on('GET', serviceRoute, (request) async {
          if (reads++ == 0 && firstPrice != null) await firstPrice;
          final german = request.query['buyerCountry']?.single == 'DE';
          return FakeReply(
            200,
            serviceJson({
              'price': {
                'currency': 'GBP',
                'fxRate': '1',
                'net': '10.0000',
                'tax': german ? '1.9000' : '2.0000',
                'gross': german ? '11.9000' : '12.0000',
                'taxRate': german ? '19.0000' : '20.0000',
              },
            }),
          );
        });
      await signInRetail(app, account: account);
      return app;
    }

    Future<void> change(TestApp app, Map<String, Object?> profile) async {
      app.api.reply('GET', '/store/v1/me', {...me, ...profile});
      await app.container.read(sessionControllerProvider.notifier).reloadAccount();
      await settle();
    }

    Future<void> expectGerman(TestApp app) async {
      expect((app.form.country, app.form.estimatedTotal), ('DE', Money.parse('11.9000', 'GBP')));
      app.controller.setInput('imei', imei);
      await app.submit();
      expect((app.created.single.body! as Map)['country'], 'DE');
    }

    test('elsewhere since the app started is read when the form opens', () async {
      final app = await retail();
      app.api.reply('GET', '/store/v1/me', {...me, 'country': 'DE'});
      await app.open();
      await expectGerman(app);
    });

    test('before the first price has arrived does not leave the old country\'s price', () async {
      final price = Completer<void>();
      final app = await retail(firstPrice: price.future);
      app.api.reply('GET', '/store/v1/me', {...me, 'country': 'DE'});
      await app.open();
      expect(app.state, isA<FormLoading>());
      price.complete();
      await settle();
      await expectGerman(app);
    });

    test('while the form is open is taken over', () async {
      final app = await retail();
      await app.open();
      expect(app.form.country, 'GB');
      await change(app, {'country': 'DE'});
      await expectGerman(app);
    });

    test('in its email alone is taken over, and costs no new price', () async {
      final app = await retail();
      await app.open();
      await change(app, {'email': 'new@example.com'});
      expect(app.form.email, 'new@example.com');
      expect(app.priceReads, hasLength(1));
    });

    test('in something else leaves the form alone', () async {
      final app = await retail(refused: (field: 'country', code: 'unsupported'));
      await app.open();
      app.controller.setInput('imei', imei);
      await app.submit();
      await change(app, {'name': 'Another Name'});
      expect(app.form.problem, isNotNull);
      expect(app.priceReads, hasLength(1));
    });

    test('drops the refusal of the old country', () async {
      final app = await retail(refused: (field: 'country', code: 'unsupported'));
      await app.open();
      app.controller.setInput('imei', imei);
      await app.submit();
      expect(app.form.problem, isNotNull);
      await change(app, {'country': 'DE'});
      expect((app.form.problem, app.form.region), (null, ''));
    });

    test('drops the region of the old country, and what was said about it', () async {
      final app = await retail(
        config: configJson(
          taxRates: [
            for (final region in ['ON', 'QC'])
              {'country': 'CA', 'region': region, 'ratePercent': '13.0000', 'taxType': 'hst', 'label': 'HST'},
          ],
        ),
        account: {'country': 'CA'},
        refused: (field: 'region', code: 'unsupported'),
      );
      await app.open();
      app.controller
        ..setInput('imei', imei)
        ..setRegion('ON');
      await app.submit();
      expect((app.form.region, app.form.errors.keys.single), ('ON', 'region'));
      await change(app, {'country': 'DE'});
      expect(app.form.region, '');
      expect(app.form.regions, isEmpty);
      expect(app.form.errors, isEmpty);
    });

    test('drops what was said about the country typed here, once the profile has one', () async {
      final app = await retail(refused: (field: 'country', code: 'unsupported'), account: {'country': ''});
      await app.open();
      app.controller
        ..setInput('imei', imei)
        ..setCountry('GB');
      await app.submit();
      expect((app.form.asksCountry, app.form.errors.keys.single), (true, 'country'));
      await change(app, {'country': 'DE'});
      expect((app.form.asksCountry, app.form.country), (false, 'DE'));
      expect(app.form.errors, isEmpty);
    });

    test('during the anti-bot check is what is sent', () async {
      final app = await retail();
      await app.open();
      app.controller.setInput('imei', imei);
      final check = Completer<void>();
      app.human.gate = check.future;
      final sending = app.controller.submit();
      await settle();
      app.api.reply('GET', '/store/v1/me', {...me, 'country': 'DE'});
      await app.container.read(sessionControllerProvider.notifier).reloadAccount();
      await settle();
      check.complete();
      await sending;
      expect((app.created.single.body! as Map)['country'], 'DE');
    });

    test('in nothing reads the price once', () async {
      final app = await retail();
      await app.open();
      expect(app.priceReads, hasLength(1));
    });
  });

  group('typing and checks', () {
    test('checks run on "continue" and the messages follow the typing afterwards', () async {
      final app = _guest();
      await app.open();
      app.controller.setEmail('nope');
      expect(app.form.errors, isEmpty);
      await app.submit();
      expect(app.form.errors, {
        'email': 'Enter a valid email address.',
        'country': 'This field is required.',
        'inputs.imei': 'This field is required.',
      });
      expect(app.created, isEmpty);
      expect(app.human.asked, 0);
      app.controller.setEmail('buyer@example.com');
      expect(app.form.errors.containsKey('email'), isFalse);
      app.controller.setInput('imei', '123');
      expect(app.form.errors['inputs.imei'], 'An IMEI has 15 digits.');
    });

    test('a region is asked only for a country that taxes by region', () async {
      final app = _guest(
        config: configJson(
          taxRates: [
            {'country': 'CA', 'region': 'QC', 'ratePercent': '14.9750', 'taxType': 'gst', 'label': 'Quebec'},
            {'country': 'GB', 'region': '', 'ratePercent': '20.0000', 'taxType': 'vat', 'label': 'UK VAT'},
          ],
        ),
      );
      app.api.reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      expect(app.form.regions, isEmpty);
      app.controller.setCountry('CA');
      await settle();
      expect(app.form.regions, ['QC']);
      app.controller.setRegion('QC');
      await settle();
      expect(app.priceReads.last.query['region'], ['QC']);
      await app.submit();
      expect((app.created.single.body! as Map)['region'], 'QC');
    });

    test('another country drops the region and what was said about it', () async {
      final app = _guest(
        config: configJson(
          taxRates: [
            for (final (country, region) in [('CA', 'QC'), ('US', 'TX')])
              {'country': country, 'region': region, 'ratePercent': '10.0000', 'taxType': 'gst', 'label': region},
          ],
        ),
      );
      app.api.problem('POST', sessions, 422, 'VALIDATION_ERROR', errors: [(field: 'region', code: 'required')]);
      await app.open();
      await app.fill();
      app.controller.setCountry('CA');
      await app.submit();
      expect(app.form.errors, {'region': 'This field is required.'});
      app.controller.setCountry('US');
      expect(app.form.errors, isEmpty);

      app.controller
        ..setRegion('TX')
        ..setCountry('CA')
        ..setCountry('US');
      expect(app.form.region, '');
      await settle();
      expect(app.priceReads.last.query.containsKey('region'), isFalse);
    });

    test('the total is the price times the quantity, with tax once the country is known', () async {
      final app = _guest(service: serviceJson(rule(1, 10)));
      await app.open();
      app.controller.setQuantity('3');
      expect(app.form.estimatedTotal, Money.parse('9.6000', 'GBP'));
      app.controller.setCountry('GB');
      await settle();
      expect(app.form.estimatedTotal, Money.parse('11.5200', 'GBP'));
      expect(app.form.estimatedTax, Money.parse('1.9200', 'GBP'));
    });

    test('the tax of several is rounded once, as the checkout does it', () async {
      // One alone costs 0.50 and 0.095 tax, which is 0.10 in whole cents. Ten are 5.95, not 6.00.
      final app = _guest(
        service: serviceJson({
          ...rule(1, 10),
          'price': {
            'currency': 'GBP',
            'fxRate': '1',
            'net': '0.5000',
            'tax': '0.1000',
            'gross': '0.6000',
            'taxRate': '19.0000',
          },
        }),
      );
      await app.open();
      app.controller.setCountry('DE');
      await settle();
      expect(app.form.estimatedTotal, Money.parse('0.6000', 'GBP'));
      app.controller.setQuantity('10');
      expect(app.form.estimatedTax, Money.parse('0.9500', 'GBP'));
      expect(app.form.estimatedTotal, Money.parse('5.9500', 'GBP'));
    });
  });

  group('the indicative price', () {
    test('a late answer for an older choice is dropped', () async {
      final app = _guest();
      final late = Completer<FakeReply>();
      await app.open();
      app.api.on('GET', serviceRoute, (_) => late.future);
      app.api.reply(
        'GET',
        serviceRoute,
        serviceJson({
          'price': {'currency': 'GBP', 'fxRate': '1', 'net': '7.0000', 'tax': '0', 'gross': '7.0000', 'taxRate': '0'},
        }),
      );
      app.controller.setCountry('DE');
      expect(app.form.pricing, isTrue);
      await settle();
      app.controller.setCountry('GB');
      await settle();
      late.complete(
        FakeReply(
          200,
          serviceJson({
            'price': {'currency': 'GBP', 'fxRate': '1', 'net': '9.0000', 'tax': '0', 'gross': '9.0000', 'taxRate': '0'},
          }),
        ),
      );
      await settle();
      expect(app.form.estimatedTotal, Money.parse('7', 'GBP'));
      expect(app.form.pricing, isFalse);
    });

    test('is read again in the currency that was chosen', () async {
      final app = _guest();
      await app.open();
      await app.container.read(currencyProvider.notifier).follow('GBP');
      await settle();
      expect(app.priceReads.last.query['currency'], ['GBP']);
      expect(app.form.currency, 'GBP');
    });

    test('a failed read keeps the price that is shown', () async {
      final app = _guest();
      await app.open();
      app.api.problem('GET', serviceRoute, 500, 'INTERNAL_ERROR');
      app.controller.setCountry('GB');
      await settle();
      expect(app.form.estimatedTotal, Money.parse('3.8400', 'GBP'));
    });

    test('a new quantity rule replaces a quantity it refuses and says so', () async {
      final app = _guest(service: serviceJson(rule(1, 10)));
      await app.open();
      app.controller.setQuantity('5');
      app.api.reply('GET', serviceRoute, serviceJson(rule(1, 3)));
      app.controller.setCountry('GB');
      await settle();
      expect((app.form.quantity, app.form.quantityChanged), ('1', true));
    });

    test('a quantity the new rule accepts stays', () async {
      final app = _guest(service: serviceJson(rule(1, 10)));
      await app.open();
      app.controller.setQuantity('3');
      app.api.reply('GET', serviceRoute, serviceJson(rule(1, 5)));
      app.controller.setCountry('GB');
      await settle();
      expect((app.form.quantity, app.form.quantityChanged), ('3', false));
    });

    test('a wished quantity the service does not sell is replaced with a notice', () async {
      final app = _guest(service: serviceJson(rule(5, 50, [5, 10])));
      final state = await app.open((slug: slug, quantity: 7)) as FormReady;
      expect((state.quantity, state.quantityChanged), ('5', true));
    });
  });

  group('sending', () {
    test('sends what was typed with a new anti-bot token and keeps the checkout to resume', () async {
      final app = _guest()..api.reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      await app.submit();
      final request = app.created.single;
      expect(request.body, {
        'serviceId': 1,
        'email': 'buyer@example.com',
        'country': 'GB',
        'currency': 'USD',
        'quantity': 1,
        'inputs': {'imei': imei},
      });
      expect(request.headers['x-turnstile-token'], isNotEmpty);
      expect((app.state as FormOpened).token, token);
      final kept = await app.container.read(unfinishedCheckoutStoreProvider).read();
      expect((kept!.token, kept.slug, kept.quantity, kept.ownerId), (token, slug, 1, null));
    });

    test('two taps send once', () async {
      final app = _guest()..api.reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      await Future.wait([app.controller.submit(), app.controller.submit()]);
      expect(app.created, hasLength(1));
    });

    test('a failed anti-bot check sends nothing', () async {
      final app = _guest();
      await app.open();
      await app.fill();
      app.human.failure = const HumanCheckFailure(reason: 'closed');
      await app.submit();
      expect(app.created, isEmpty);
      expect(app.form.problem!.message, 'The anti-bot check failed. Try again.');
      expect(app.form.sending, isFalse);
    });

    Future<TestApp> refused(int status, String code, {List<({String field, String code})> errors = const []}) async {
      final app = _guest()..api.problem('POST', sessions, status, code, errors: errors);
      await app.open();
      await app.fill();
      await app.submit();
      return app;
    }

    test('a guest is told to sign in once the shop lets no guests in any more', () async {
      final app = await refused(401, 'UNAUTHORIZED');
      expect(app.form.problem!.message, 'Guest checkout is turned off. Sign in to continue.');
      expect(app.form.problem!.wayOut, CheckoutWayOut.signIn);
    });

    test('a 401 does not end a session by itself', () async {
      final app = checkoutApp()..api.problem('POST', sessions, 401, 'UNAUTHORIZED');
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      await app.submit();
      expect(app.form.problem!.message, 'Sign in to continue.');
      expect(app.form.problem!.wayOut, CheckoutWayOut.signIn);
      expect(app.form.inputs['imei'], imei);
      expect(app.container.read(sessionControllerProvider), isA<SignedIn>());
    });

    test('a session that has ended asks to sign in, and the same account finds what it typed', () async {
      final app = checkoutApp()..api.problem('POST', sessions, 401, 'UNAUTHORIZED');
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      app.api.problem('GET', '/store/v1/me', 401, 'UNAUTHORIZED');
      await app.submit();
      expect(app.state, isA<FormSignIn>());
      await signInRetail(app);
      await settle();
      expect(app.form.inputs['imei'], imei);
    });

    test('a suspended buyer is sent to support', () async {
      final app = await refused(403, 'ACCOUNT_SUSPENDED');
      expect(app.form.problem!.wayOut, CheckoutWayOut.support);
      expect(app.form.problem!.reference, 'Reference: req-1');
    });

    test('maintenance says when it is expected to end', () async {
      final app = _guest()
        ..api.problem('POST', sessions, 503, 'MAINTENANCE', extensions: {'expectedEndAt': '2026-11-09T17:45:00.000Z'});
      await app.open();
      await app.fill();
      await app.submit();
      expect(app.form.problem!.message, endsWith('Expected back around Nov 9, 2026, 5:45 PM UTC.'));
    });

    test('a rank that changed to merchant moves to the merchant order form', () async {
      final app = checkoutApp()..api.problem('POST', sessions, 403, 'RANK_NOT_ALLOWED');
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      app.api.reply('GET', '/store/v1/me', {
        ...contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>,
        'rank': {'id': 2, 'name': 'Reseller', 'kind': 'merchant', 'discountPercent': '0.0000'},
      });
      await app.submit();
      expect(app.state, isA<FormMerchant>());
    });

    test('an invalid IMEI belongs to the main input', () async {
      for (final errors in [
        [(field: 'imei', code: 'invalid_imei')],
        <({String field, String code})>[],
      ]) {
        final app = await refused(422, 'INVALID_IMEI', errors: errors);
        expect(app.form.errors.keys, ['inputs.imei'], reason: '$errors');
        expect(app.form.problem, isNull);
      }
    });

    test('a field without a box becomes the message of the form', () async {
      final app = await refused(422, 'VALIDATION_FAILED', errors: [(field: 'body', code: 'custom')]);
      expect(app.form.errors, isEmpty);
      expect(app.form.problem!.message, 'This value is not valid.');
    });

    test('a service that cannot be sold is said on the whole form', () async {
      final app = await refused(422, 'VALIDATION_FAILED', errors: [(field: 'serviceId', code: 'not_orderable')]);
      expect(app.form.problem!.message, 'This service cannot be bought online.');
      expect(app.form.problem!.wayOut, CheckoutWayOut.support);
    });

    Future<TestApp> refusedQuantity(Map<String, Object?> drawnAs, Map<String, Object?> now) async {
      final app = _guest(service: serviceJson(drawnAs));
      app.api.problem('POST', sessions, 422, 'VALIDATION_FAILED', errors: [(field: 'quantity', code: 'too_big')]);
      await app.open();
      await app.fill();
      app.controller.setQuantity('8');
      app.api.reply('GET', serviceRoute, serviceJson(now));
      await app.submit();
      return app;
    }

    test('a refused quantity of packs is chosen again, with the rule of today', () async {
      final app = await refusedQuantity(rule(1, 10), rule(5, 50, [5, 10]));
      expect(app.form.quantity, '');
      expect(app.form.errors['quantity'], 'Choose one of these quantities: 5, 10.');
      expect(app.form.sending, isFalse);
    });

    test('a refused quantity of a range stays to be corrected', () async {
      final app = await refusedQuantity(rule(1, 10), rule(1, 5));
      expect(app.form.quantity, '8');
      expect(app.form.errors['quantity'], 'Enter a quantity from 1 to 5.');
    });

    test('a refused quantity without a box is said on the whole form', () async {
      final app = await refusedQuantity(rule(1, 10), rule(1, 1));
      expect(app.form.errors, isEmpty);
      expect(app.form.problem!.message, 'This service sells 1 per order.');
    });
  });

  group('boxes that staff change while the form is open', () {
    Map<String, Object?> box(
      String key,
      String label, {
      String type = 'text',
      bool required = false,
      List<String> options = const [],
    }) => {
      'key': key,
      'label': label,
      'fieldType': type,
      'options': options,
      'required': required,
      'isMainInput': key == 'imei',
    };
    final device = box('imei', 'IMEI', type: 'imei', required: true);

    /// The form with [before] is sent as [typed] while the service already asks for [now], and is refused for [refused].
    Future<TestApp> changed(
      List<Map<String, Object?>> before,
      List<Map<String, Object?>>? now, {
      required ({String field, String code}) refused,
      Map<String, String> typed = const {},
    }) async {
      final app = _guest(service: serviceJson({'fields': before}));
      app.api
        ..problem('POST', sessions, 422, 'VALIDATION_FAILED', errors: [refused])
        ..reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      typed.forEach(app.controller.setInput);
      now == null
          ? app.api.problem('GET', serviceRoute, 500, 'INTERNAL_ERROR')
          : app.api.reply('GET', serviceRoute, serviceJson({'fields': now}));
      await app.submit();
      expect(app.form.sending, isFalse);
      return app;
    }

    test('one that is gone is named, and what was typed there is not sent again', () async {
      final app = await changed(
        [device, box('remark', 'Remark')],
        [device],
        refused: (field: 'inputs.remark', code: 'unknown_field'),
        typed: {'remark': 'Blue'},
      );
      expect(app.form.service.fields.map((field) => field.key), ['imei']);
      expect(app.form.errors, isEmpty);
      expect(app.form.problem!.message, 'This service no longer asks for: Remark. Check the form, then continue.');
      await app.submit();
      expect((app.created.last.body! as Map)['inputs'], {'imei': imei});
      expect(app.state, isA<FormOpened>());
    });

    test('a new one is there, with the word that it is missing', () async {
      final app = await changed(
        [device],
        [device, box('serial', 'Serial number', type: 'serial', required: true)],
        refused: (field: 'inputs.serial', code: 'required'),
      );
      expect(app.form.service.fields.map((field) => field.key), ['imei', 'serial']);
      expect(app.form.errors, {'inputs.serial': 'This field is required.'});
      expect(app.form.problem, isNull);
    });

    test('one with other choices offers those of today', () async {
      Map<String, Object?> network(List<String> options) =>
          box('network', 'Network', type: 'select', required: true, options: options);
      final app = await changed(
        [
          device,
          network(['O2 UK', 'EE UK']),
        ],
        [
          device,
          network(['EE UK', 'Three UK']),
        ],
        refused: (field: 'inputs.network', code: 'invalid_option'),
        typed: {'network': 'O2 UK'},
      );
      expect(app.form.service.fields.last.options, ['EE UK', 'Three UK']);
      expect(app.form.errors, {'inputs.network': 'Choose one of the offered options.'});
    });

    test('keep the refusal under the box on screen when they cannot be read', () async {
      final app = await changed(
        [device, box('serial', 'Serial number', type: 'serial')],
        null,
        refused: (field: 'inputs.serial', code: 'invalid_format'),
      );
      expect(app.form.errors.keys, ['inputs.serial']);
      expect(app.form.problem, isNull);
    });
  });

  group('the way back from the checkout', () {
    test('finds what was typed, with the price of today, and can open another checkout', () async {
      final app = _guest(service: serviceJson(rule(1, 10)))..api.reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      app.controller.setQuantity('4');
      await app.submit();
      expect(app.state, isA<FormOpened>());
      final before = app.priceReads.length;
      app.api.reply('GET', serviceRoute, serviceJson(rule(1, 5)));
      app.controller.takeUpAgain();
      expect(app.form.quantity, '4');
      expect(app.form.inputs, {'imei': imei});
      expect((app.form.email, app.form.country, app.form.sending), ('buyer@example.com', 'GB', false));
      await settle();
      expect(app.priceReads, hasLength(before + 1));
      expect(app.form.service.quantity.mode, isA<RangeQuantity>().having((range) => range.max, 'max', 5));
      expect(app.form.pricing, isFalse);
      await app.submit();
      expect(app.created, hasLength(2));
      expect(app.created.last.body, app.created.first.body);
      expect(app.state, isA<FormOpened>());
    });

    test('finds that the service is gone, when it is', () async {
      final app = _guest()..api.reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      await app.submit();
      app.api.problem('GET', serviceRoute, 404, 'NOT_FOUND');
      app.controller.takeUpAgain();
      await settle();
      expect((app.state as FormClosed).reason, CheckoutClosedReason.gone);
    });

    test('brings nothing back of an account that left meanwhile', () async {
      final app = checkoutApp()..api.reply('POST', sessions, checkoutJson(), status: 201);
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      await app.submit();
      expect(app.state, isA<FormOpened>());
      app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
      await settle();
      expect(app.state, isA<FormSignIn>());
      app.controller.takeUpAgain();
      expect(app.state, isA<FormSignIn>());
    });
  });

  group('a value changed while it is sent', () {
    test('leaves the request as it was checked', () async {
      final app = _guest(service: serviceJson(rule(1, 10)));
      app.api.reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      app.controller.setQuantity('5');
      final sending = app.controller.submit();
      app.controller
        ..setEmail('x')
        ..setCountry('DE')
        ..setInput('imei', '123')
        ..setQuantity('');
      await sending;
      expect(app.created.single.body, {
        'serviceId': 1,
        'email': 'buyer@example.com',
        'country': 'GB',
        'currency': 'USD',
        'quantity': 5,
        'inputs': {'imei': imei},
      });
    });
  });

  group('a refused value of an account without a box for it', () {
    Future<FormReady> refused(String field, String code) async {
      final app = checkoutApp()
        ..api.problem('POST', sessions, 422, 'VALIDATION_FAILED', errors: [(field: field, code: code)]);
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      await app.submit();
      return app.form;
    }

    test('becomes the message of the form', () async {
      for (final (field, code, message, wayOut) in [
        ('email', 'blocked', 'Your email is blocked. Contact support.', CheckoutWayOut.support),
        ('country', 'unsupported', 'We do not sell to this country yet.', null),
        ('currency', 'not_offered', 'This currency is not offered. Choose another one.', null),
      ]) {
        final form = await refused(field, code);
        expect(form.errors, isEmpty, reason: field);
        expect((form.problem?.message, form.problem?.wayOut), (message, wayOut), reason: field);
        expect(form.problem!.reference, 'Reference: req-1', reason: field);
      }
    });
  });

  group('a form that is over', () {
    test('stays opened when a price or a currency arrives afterwards', () async {
      final app = _guest()..api.reply('POST', sessions, checkoutJson(), status: 201);
      await app.open();
      await app.fill();
      final late = Completer<FakeReply>();
      app.api.on('GET', serviceRoute, (_) => late.future);
      app.controller.setCountry('DE');
      await app.submit();
      expect(app.state, isA<FormOpened>());
      late.complete(FakeReply(200, serviceJson()));
      await settle();
      expect(app.state, isA<FormOpened>());
      final reads = app.priceReads.length;
      await app.container.read(currencyProvider.notifier).follow('GBP');
      await settle();
      expect(app.state, isA<FormOpened>());
      expect(app.priceReads, hasLength(reads));
    });

    test('stays with the merchant when the account cannot be read again', () async {
      final app = checkoutApp()..api.problem('POST', sessions, 403, 'RANK_NOT_ALLOWED');
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      app.api.problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR');
      await app.submit();
      await app.container.read(currencyProvider.notifier).follow('GBP');
      await settle();
      expect(app.state, isA<FormMerchant>());
    });

    test('stays closed when the sending that was under way is refused', () async {
      final app = _guest();
      final held = Completer<FakeReply>();
      app.api.on('POST', sessions, (_) => held.future);
      await app.open();
      await app.fill();
      final sending = app.controller.submit();
      await settle();
      app.api.problem('GET', serviceRoute, 404, 'NOT_FOUND');
      app.controller.setCountry('DE');
      await settle();
      held.complete(problemReply(422, 'VALIDATION_FAILED'));
      await sending;
      expect((app.state as FormClosed).reason, CheckoutClosedReason.gone);
    });
  });

  group('the account changes', () {
    test('a guest who signs in keeps what was typed', () async {
      final app = _guest();
      await app.open();
      await app.fill();
      await signInRetail(app);
      await settle();
      expect(app.form.inputs['imei'], imei);
      expect(app.form.emailLocked, isTrue);
    });

    test('a sign-out keeps nothing of the account for a guest', () async {
      final app = _guest();
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      app.api.reply('POST', '/client/auth/logout', null, status: 204);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await settle();
      expect(app.form.inputs, isEmpty);
      expect(app.form.email, '');
    });

    test('an account that leaves while the anti-bot check runs sends nothing', () async {
      final app = checkoutApp();
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      final check = Completer<void>();
      app.human.gate = check.future;
      final sending = app.controller.submit();
      await settle();
      // Both in one turn: the form has not followed the session yet.
      app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
      check.complete();
      await sending;
      await settle();
      expect(app.human.asked, 1);
      expect(app.created, isEmpty);
      expect(app.state, isA<FormSignIn>());
    });

    test('an answer for the account that left is dropped', () async {
      final app = checkoutApp();
      final held = Completer<FakeReply>();
      app.api.on('POST', sessions, (_) => held.future);
      await signInRetail(app);
      await app.open();
      app.controller.setInput('imei', imei);
      final sending = app.controller.submit();
      await settle();
      app.api.reply('POST', '/client/auth/logout', null, status: 204);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      held.complete(FakeReply(201, checkoutJson()));
      await sending;
      await settle();
      expect(app.state, isA<FormSignIn>());
      expect(await app.container.read(unfinishedCheckoutStoreProvider).read(), isNull);
    });

    test('nothing stays while the service is read for another account', () async {
      final app = checkoutApp();
      await signInRetail(app);
      await app.open();
      await app.signIn(AccountFamily.store, account: {'id': 999, 'email': 'other@example.com'});
      await settle();
      expect(app.form.email, 'other@example.com');
      expect(app.form.inputs, isEmpty);
    });
  });
}
