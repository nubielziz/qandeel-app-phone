import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'checkout_helpers.dart';
import 'quick_taps.dart';

const _imei = '356938035643809';
final _continue = find.widgetWithText(AppButton, 'Continue to payment');

/// A service sold from 2 to 50, with a price of 3.20 and 20% tax.
Map<String, Object?> get _several => serviceJson({...rule(2, 50), 'imageUrl': null});

/// The box of a form with this name above it.
Finder _box(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(EditableText),
);

Finder _step(String label) => find.byWidgetPredicate((widget) => widget is AppIconButton && widget.label == label);

Future<void> _show(LiveScreen screen, {String? imei, int? quantity}) =>
    screen.show(CheckoutFormPage(slug: slug, imei: imei, quantity: quantity));

/// A visitor of a shop that lets guests buy, with the form open.
Future<void> _guest(LiveScreen screen, {Map<String, Object?>? service, Map<String, Object?>? config}) async {
  screen.shop(service: service ?? serviceJson({'imageUrl': null}), config: config);
  await _show(screen);
}

Future<void> _chooseCountry(LiveScreen screen, String name) async {
  await screen.tap(find.text('Select your country'));
  await screen.tap(find.text(name).last);
  await screen.pass();
}

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures(
      'buy_customer_details',
      prepare: (screen) async {
        screen.shop();
        await screen.customer();
      },
      page: () => const CheckoutFormPage(slug: slug, imei: _imei),
    );
    screenPictures(
      'buy_customer_details_guest',
      environment: guestBuild,
      height: 1240,
      prepare: (screen) async => screen.shop(service: _several),
      page: () => const CheckoutFormPage(slug: slug, quantity: 3),
      after: (screen) async {
        await _chooseCountry(screen, 'United Kingdom');
        await screen.tap(_continue);
      },
    );
    screenPictures(
      'buy_customer_details_refused',
      prepare: (screen) async {
        screen
          ..shop()
          ..api.problem('POST', sessions, 403, 'ACCOUNT_SUSPENDED');
        await screen.customer();
      },
      page: () => const CheckoutFormPage(slug: slug, imei: _imei),
      after: (screen) => screen.tap(_continue),
    );
    screenPictures(
      'buy_customer_details_loading',
      prepare: (screen) async {
        screen.shop(waits: true);
        await screen.customer();
      },
      page: () => const CheckoutFormPage(slug: slug),
    );
    screenPictures(
      'buy_customer_details_sign_in',
      prepare: (screen) async => screen.shop(),
      page: () => const CheckoutFormPage(slug: slug),
    );
  });

  group('the form', () {
    testScreen('sends what was typed, and still holds it on the way back from the checkout', (screen) async {
      screen
        ..shop(service: _several)
        ..api.reply('POST', sessions, openJson());
      await screen.signIn(AccountFamily.store);
      screen.api.reply('GET', session, openJson());
      await _show(screen, imei: imei);
      await screen.type(_box('Quantity'), '4');
      await screen.tap(_continue);
      await screen.pass(1000);

      final sent = screen.api.sent('POST', sessions).single.body! as Map<String, dynamic>;
      expect(sent, containsPair('serviceId', 1));
      expect(sent, containsPair('email', 'daniel.whitmore@example.com'));
      expect(sent, containsPair('country', 'GB'));
      expect(sent, containsPair('quantity', 4));
      expect(sent, containsPair('inputs', {'imei': imei}));
      expect(find.byType(CheckoutFormPage), findsNothing);
      expect(screen.tester.widget<CheckoutPage>(find.byType(CheckoutPage)).token, token);

      await screen.back();
      await screen.pass(1000);
      expect(find.byType(CheckoutPage), findsNothing);
      expect(screen.tester.widget<EditableText>(_box('Quantity')).controller.text, '4');
      expect(find.text('This IMEI is valid.'), findsOneWidget);
      expect(_continue.hitTestable(), findsOneWidget);
      expect(screen.tester.widget<AppButton>(_continue).busy, isFalse);
    });

    testScreen('asks a guest for the email and the country, an account for neither', environment: guestBuild, (
      screen,
    ) async {
      await _guest(screen);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Country'), findsOneWidget);
      expect(find.text('Tax is added once you choose your country.'), findsOneWidget);
      expect(find.text('Price'), findsOneWidget);
      await screen.signIn(AccountFamily.store);
      await screen.settle();
      expect(find.text('Email'), findsNothing);
      expect(find.text('Country'), findsNothing);
      expect(find.byType(SecurityCheckCard), findsOneWidget);
    });

    testScreen('reads out each box once, and what is wrong after it', environment: guestBuild, (screen) async {
      await _guest(screen);
      await screen.tap(_continue);
      await screen.pass();
      final words = readInOrder(screen.tester);
      const missing = 'This field is required.';
      expect(words.where((part) => missing.allMatches(part).length > 1), isEmpty);
      expect(words, containsAllInOrder([startsWith('IMEI, $missing'), missing, 'Email, $missing', missing]));
      expect(spoken('IMEI'), findsNothing);
    });

    testScreen('keeps nothing of an account that signs out', environment: guestBuild, (screen) async {
      screen.shop(service: _several);
      await screen.signIn(AccountFamily.store);
      await _show(screen);
      await screen.type(_box('Quantity'), '4');
      screen.api.reply('POST', '/client/auth/logout', null, status: 204);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.settle();
      expect(screen.tester.widget<EditableText>(_box('Email')).controller.text, isEmpty);
      expect(find.textContaining('daniel.whitmore'), findsNothing);
    });

    testScreen('fills the box of the IMEI once', (screen) async {
      screen.shop();
      await screen.customer();
      await _show(screen, imei: _imei);
      expect(find.text('This IMEI is valid.'), findsOneWidget);
      await screen.tap(find.text('Edit'));
      await screen.type(_box('IMEI'), '');
      await screen.container.read(currencyProvider.notifier).follow('GBP');
      await screen.settle();
      expect(find.text('This IMEI is valid.'), findsNothing);
      expect(screen.tester.widget<EditableText>(_box('IMEI')).controller.text, isEmpty);
    });

    testScreen('says what is wrong under the boxes, takes the first one and sends nothing', environment: guestBuild, (
      screen,
    ) async {
      await _guest(screen);
      await screen.tap(_continue);
      // The IMEI, the email and the country.
      expect(find.text('This field is required.'), findsNWidgets(3));
      expect(screen.api.sent('POST', sessions), isEmpty);
      expect(screen.tester.widget<EditableText>(_box('IMEI')).focusNode.hasFocus, isTrue);
      // A box that is right loses its sentence while it is typed in.
      await screen.type(_box('Email'), 'buyer@example.com');
      await screen.pass();
      expect(find.text('This field is required.'), findsNWidgets(2));
    });

    testScreen('puts a refusal under its box and gives it the focus', environment: guestBuild, (screen) async {
      await _guest(screen);
      screen.api.problem('POST', sessions, 422, 'VALIDATION_FAILED', errors: [(field: 'email', code: 'invalid_email')]);
      await screen.type(_box('IMEI'), imei);
      await screen.type(_box('Email'), 'buyer@example.com');
      await _chooseCountry(screen, 'United Kingdom');
      await screen.tap(_continue);
      expect(screen.api.sent('POST', sessions), hasLength(1));
      final email = screen.tester.widget<EditableText>(_box('Email'));
      expect(email.focusNode.hasFocus, isTrue);
      expect(email.controller.text, 'buyer@example.com');
    });

    testScreen('shows a refusal of the whole order over the button, with the way out', (screen) async {
      screen
        ..shop()
        ..api.problem('POST', sessions, 403, 'ACCOUNT_SUSPENDED');
      await screen.customer();
      await _show(screen, imei: _imei);
      await screen.tap(_continue);
      expect(find.descendant(of: find.byType(Refusal), matching: find.text('Reference: req-1')), findsOneWidget);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, const [AppDestination.support()]);
    });

    testScreen('sends once, however often the button is tapped', (screen) async {
      final gate = Completer<void>();
      screen
        ..shop()
        ..api.reply('POST', sessions, openJson())
        ..api.reply('GET', session, openJson())
        ..app.human.gate = gate.future;
      await screen.customer();
      await _show(screen, imei: _imei);
      await screen.tap(_continue);
      expect(screen.tester.widget<AppButton>(_continue).busy, isTrue);
      await screen.tester.tap(_continue, warnIfMissed: false);
      await screen.pass();
      gate.complete();
      await screen.pass();
      expect(screen.api.sent('POST', sessions), hasLength(1));
    });

    testScreen('changes a quantity by one within its rule', (screen) async {
      screen.shop(service: serviceJson({...rule(2, 3), 'imageUrl': null}));
      await screen.customer();
      await _show(screen);
      await screen.tap(find.bySemanticsLabel('One more'));
      expect(screen.tester.widget<EditableText>(_box('Quantity')).controller.text, '3');
      expect(screen.tester.widget<AppIconButton>(_step('One more')).onTap, isNull);
      await screen.tap(find.bySemanticsLabel('One less'));
      expect(screen.tester.widget<EditableText>(_box('Quantity')).controller.text, '2');
      expect(screen.tester.widget<AppIconButton>(_step('One less')).onTap, isNull);
    });

    testScreen('offers packs in a sheet and says that the wanted quantity is not sold', (screen) async {
      screen.shop(
        service: serviceJson({
          ...rule(1, 100, [10, 50, 100]),
          'imageUrl': null,
        }),
      );
      await screen.customer();
      await _show(screen, quantity: 7);
      expect(find.textContaining('We chose an allowed one.'), findsOneWidget);
      await screen.tap(find.bySemanticsLabel('Quantity, 10'));
      await screen.tap(find.text('50'));
      expect(find.bySemanticsLabel('Quantity, 50'), findsOneWidget);
      expect(find.textContaining('We chose an allowed one.'), findsNothing);
      expect(find.text('Price per unit'), findsOneWidget);
    });

    testScreen('reads the price again for the country and its region', environment: guestBuild, (screen) async {
      await _guest(
        screen,
        config: configJson(
          taxRates: [
            for (final region in ['', 'CA', 'NY'])
              {'country': 'US', 'region': region, 'ratePercent': '7.0000', 'taxType': 'sales', 'label': 'Sales tax'},
          ],
        ),
      );
      expect(find.text('Region'), findsNothing);
      await _chooseCountry(screen, 'United States');
      await screen.tap(find.bySemanticsLabel(RegExp('^Region, ')));
      await screen.tap(find.text('NY'));
      final last = screen.api.sent('GET', serviceRoute).last.query;
      expect(last.values.expand((value) => value), containsAll(['US', 'NY']));
    });
  });

  group('quick taps on "Continue to payment"', () {
    for (final still in [false, true]) {
      final how = still ? 'without animations' : 'with animations';
      for (final (wait, gaps) in [
        for (final gap in [100, 200, 300, 400]) (0, [gap]),
        for (final gap in [400, 500, 600, 700]) (300, [gap]),
        (300, [250, 250, 250, 250, 250]),
      ]) {
        testScreen('after ${gaps.join(', ')} ms $how, with an answer after $wait ms, pay nothing', stillMotion: still, (
          screen,
        ) async {
          final checkout = agreed(griffinCheckout);
          screen
            ..shop()
            ..api.on('POST', sessions, (_) async {
              await Future<void>.delayed(Duration(milliseconds: wait));
              return FakeReply(201, checkout);
            })
            ..api.reply('GET', session, checkout)
            ..api.reply('POST', balanceRoute, balanceAnswer);
          await screen.customer();
          await _show(screen, imei: _imei);
          await tapInARow(screen, _continue, gaps);
          expect(find.text('Review and pay'), findsOneWidget);
          expect(find.text(r'Pay $43.30'), findsOneWidget);
          expect(screen.api.sent('POST', balanceRoute), isEmpty);
          // From here on one tap is enough.
          await screen.tap(find.text(r'Pay $43.30'));
          expect(screen.api.sent('POST', balanceRoute), hasLength(1));
          expect(screen.routes.placedOrders, hasLength(1));
        });
      }
    }
  });

  group('no form', () {
    testScreen('leads a visitor to the sign-in and to a new account', (screen) async {
      screen.shop();
      await _show(screen);
      await screen.tap(find.text('Sign in'));
      await screen.tap(find.text('Create an account'));
      expect(screen.routes.visited, const [AppDestination.signIn(), AppDestination.signUp()]);
      expect(_continue, findsNothing);
    });

    testScreen('hands a merchant over to the order form, with the IMEI', (screen) async {
      screen.shop();
      await screen.signIn(AccountFamily.client);
      await _show(screen, imei: _imei, quantity: 2);
      expect(screen.routes.ordersAgain, [(serviceId: 1, imei: _imei, quantity: 2)]);
      expect(find.text('Order at your price'), findsOneWidget);
    });

    testScreen('says that a service is gone', (screen) async {
      screen.api
        ..reply('GET', '/store/v1/config', configJson())
        ..problem('GET', serviceRoute, 404, 'NOT_FOUND');
      await screen.customer();
      await _show(screen);
      expect(find.text('Service not found'), findsOneWidget);
      await screen.tap(find.text('Browse services'));
      expect(screen.routes.replaced, const [AppDestination.services()]);
    });

    testScreen('leaves file services to the team', (screen) async {
      screen.shop(service: serviceJson({'type': 'file'}));
      await screen.customer();
      await _show(screen);
      expect(find.text('This service cannot be bought online yet'), findsOneWidget);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, const [AppDestination.support()]);
    });

    testScreen('tries again after a failure', (screen) async {
      screen.api
        ..reply('GET', '/store/v1/config', configJson())
        ..on('GET', serviceRoute, (_) => FakeReply.unreachable())
        ..on('GET', serviceRoute, (_) => FakeReply.unreachable())
        ..on('GET', serviceRoute, (_) => FakeReply.unreachable());
      await screen.customer();
      await _show(screen);
      expect(find.text('You are offline'), findsOneWidget);
      while (find.text('Try again').evaluate().isNotEmpty) {
        screen.api.reply('GET', serviceRoute, gsxService);
        await screen.tap(find.text('Try again'));
        await screen.settle();
      }
      expect(_continue, findsOneWidget);
    });

    testScreen('shows at once what the page before knew of the service', (screen) async {
      screen.shop(waits: true);
      await screen.customer();
      await screen.show(
        CheckoutFormPage(slug: slug, known: ServiceDetailDto.fromJson(serviceJson()).toDomain().service),
      );
      expect(find.text('iCloud Clean / Lost Check'), findsOneWidget);
      expect(screen.tester.widget<AppButton>(_continue).onTap, isNull);
    });
  });
}
