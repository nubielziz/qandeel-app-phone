import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/account/presentation/become_merchant_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'account_support.dart';

const _send = 'Chat on WhatsApp';
const _noNumber = {'MERCHANT_WHATSAPP': ''};

BecomeMerchantPage _page() => const BecomeMerchantPage();

/// The shop sells to Jordan and to Germany.
void _shop(LiveScreen screen) {
  final config = exampleOf('/store/v1/config');
  final tax = (config['taxRates']! as List<Object?>).first! as Map<String, Object?>;
  screen.api.reply('GET', '/store/v1/config', {
    ...config,
    'taxRates': [
      for (final country in const ['JO', 'DE']) {...tax, 'country': country},
    ],
  });
}

Finder _box(String label) => find.descendant(
  of: find.byWidgetPredicate((widget) => widget is AppField && widget.label == label),
  matching: find.byType(EditableText),
);

String _typed(LiveScreen screen, String label) => screen.tester.widget<EditableText>(_box(label)).controller.text;

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'account_become',
    page: _page,
    height: 958,
    prepare: (screen) async {
      _shop(screen);
      await signInCustomer(screen);
    },
  );
  screenPictures(
    'account_become_refused',
    page: _page,
    height: 1180,
    prepare: (screen) async => _shop(screen),
    after: (screen) => screen.tap(find.text(_send)),
  );
  screenPictures(
    'account_become_sent',
    page: _page,
    prepare: (screen) async {
      _shop(screen);
      await signInCustomer(screen);
    },
    after: (screen) => screen.tap(find.text(_send)),
  );
  screenPictures(
    'account_become_not_opened',
    page: _page,
    prepare: (screen) async {
      _shop(screen);
      screen.app.launcher.succeeds = false;
      await signInCustomer(screen);
    },
    after: (screen) => screen.tap(find.text(_send)),
  );
  screenPictures(
    'account_become_support',
    page: _page,
    environment: _noNumber,
    prepare: (screen) async => _shop(screen),
  );

  testScreen('a visitor fills in the details, and they stand in the message', (screen) async {
    _shop(screen);
    await screen.show(_page());
    await screen.type(_box('First name'), ' Omar ');
    await screen.type(_box('Last name'), 'Haddad');
    await screen.type(_box('Email address'), 'omar@example.com');
    await screen.tap(find.text('Select your country'));
    await screen.tap(find.text('Jordan'));
    await screen.settle();
    await screen.type(_box('Phone number'), '790000001');
    await screen.tap(find.text(_send));

    final address = screen.app.launcher.outside.single;
    expect((address.host, address.path), ('wa.me', '/201234567890'));
    expect(address.queryParameters['text'], '''
Hello, I would like to open a merchant account.
First name: Omar
Last name: Haddad
Email address: omar@example.com
Phone number: +962 790000001
Country: Jordan''');
    expect(find.text('Send the message in WhatsApp'), findsOneWidget);
    expect(spoken('Send the message in WhatsApp'), findsOne);
    // The API gets nothing of it.
    expect({for (final request in screen.api.requests) request.path}, {'/store/v1/config'});
  });

  testScreen('a customer finds the details of the account filled in', (screen) async {
    _shop(screen);
    await signInCustomer(screen);
    await screen.show(_page());
    expect(_typed(screen, 'First name'), 'Lina');
    expect(_typed(screen, 'Last name'), 'Saleh');
    expect(_typed(screen, 'Email address'), 'lina@example.com');
    expect(find.text('Jordan'), findsOneWidget);
    expect(_typed(screen, 'Phone number'), '790000000');
    expect(find.text('Already have an account?'), findsNothing);
  });

  testScreen('a country the shop does not sell to is chosen again', (screen) async {
    shopAnswers(screen.api);
    await signInCustomer(screen);
    await screen.show(_page());
    expect(find.text('Jordan'), findsNothing);
    expect(find.text('Select your country'), findsOneWidget);
  });

  testScreen('wrong boxes say what is wrong, and the first one gets the focus', (screen) async {
    _shop(screen);
    await screen.show(_page());
    await screen.type(_box('First name'), 'Omar');
    await screen.tap(find.text(_send));

    expect(screen.app.launcher.outside, isEmpty);
    bool focused(String label) => screen.tester.widget<EditableText>(_box(label)).focusNode.hasFocus;
    expect(focused('Last name'), isTrue);
    AppField field(String label) =>
        screen.tester.widget(find.byWidgetPredicate((widget) => widget is AppField && widget.label == label));
    expect(field('First name').error, isNull);
    for (final label in ['Last name', 'Email address', 'Phone number']) {
      expect(field(label).error, isNotNull, reason: label);
    }

    // A box that is being corrected is not called wrong any more.
    await screen.type(_box('Last name'), 'H');
    expect(field('Last name').error, isNull);
    expect(field('Email address').error, isNotNull);
  });

  testScreen(
    'a wrong box is shown with its name',
    (screen) async {
      _shop(screen);
      await screen.show(_page());
      await screen.tap(find.text(_send));
      await screen.settle();
      final top = screen.tester.getBottomLeft(find.byType(TopBar)).dy;
      expect(screen.tester.getTopLeft(find.text('First name')).dy, greaterThanOrEqualTo(top));
    },
    size: smallPhone,
    text: 2,
  );

  testScreen('the keyboard leads from box to box', (screen) async {
    _shop(screen);
    await screen.show(_page());
    await screen.tap(_box('First name'));
    bool focused(String label) => screen.tester.widget<EditableText>(_box(label)).focusNode.hasFocus;
    for (final next in ['Last name', 'Email address', 'Phone number']) {
      await screen.tester.testTextInput.receiveAction(TextInputAction.next);
      await screen.pass();
      expect(focused(next), isTrue, reason: next);
    }
    await screen.tester.testTextInput.receiveAction(TextInputAction.done);
    await screen.pass();
    expect(focused('Phone number'), isFalse);
  });

  for (final (text, name) in [(1.0, 'usual'), (2.0, 'large')]) {
    testScreen(
      'on a small phone with $name text the keyboard leaves room for the last box',
      (screen) async {
        _shop(screen);
        await screen.show(_page());
        await screen.tap(_box('Phone number'));
        screen.tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await screen.settle();
        final box = screen.tester.getRect(_box('Phone number'));
        final bar = find.byType(BottomBar);
        final room = bar.evaluate().isEmpty ? smallPhone.height - 280 : screen.tester.getTopLeft(bar).dy;
        expect(box.bottom, lessThanOrEqualTo(room));
        expect(box.top, greaterThan(0));
      },
      size: smallPhone,
      text: text,
    );
  }

  testScreen('after WhatsApp the message can be opened again or changed', (screen) async {
    _shop(screen);
    await signInCustomer(screen);
    await screen.show(_page());
    await screen.tap(find.text(_send));
    await screen.tap(find.text('Open WhatsApp again'));
    expect(screen.app.launcher.outside, hasLength(2));
    expect(screen.app.launcher.outside.toSet(), hasLength(1));

    await screen.tap(find.text('Change my details'));
    expect(_typed(screen, 'First name'), 'Lina');
    await screen.type(_box('First name'), 'Leen');
    await screen.tap(find.text(_send));
    expect(screen.app.launcher.outside.last.queryParameters['text'], contains('First name: Leen'));
  });

  // What the form waits for before it opens WhatsApp.
  var offered = Future.value(countries);
  testScreen('the answer stays on show while WhatsApp is opened again', (screen) async {
    _shop(screen);
    await signInCustomer(screen);
    await screen.show(_page());
    await screen.tap(find.text(_send));

    final reading = Completer<List<Country>>();
    offered = reading.future;
    screen.container.invalidate(offeredCountriesProvider);
    await screen.tap(find.text('Open WhatsApp again'));
    expect(find.text('Send the message in WhatsApp'), findsOneWidget);
    expect(find.text(_send), findsNothing);
    expect(screen.app.launcher.outside, hasLength(1));

    screen.app.launcher.succeeds = false;
    reading.complete(countries);
    await screen.pass();
    expect(find.text('WhatsApp did not open'), findsOneWidget);
    expect(screen.app.launcher.outside, hasLength(2));
  }, overrides: [offeredCountriesProvider.overrideWith((_) => offered)]);

  testScreen('a phone without WhatsApp gets the number to copy', (screen) async {
    final copied = <Object?>[];
    screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map<Object?, Object?>)['text']);
      return null;
    });
    _shop(screen);
    await signInCustomer(screen);
    screen.app.launcher.succeeds = false;
    await screen.show(_page());
    await screen.tap(find.text(_send));
    expect(find.text('You can also message this number on WhatsApp: +20 12 3456 7890'), findsOneWidget);
    expect(spoken('WhatsApp did not open'), findsOne);
    await screen.tap(find.text('Copy the number'));
    expect(copied, ['+20 12 3456 7890']);
    expect(find.text('Number copied'), findsOneWidget);
  });

  testScreen('without a number of the team the support helps', (screen) async {
    _shop(screen);
    await screen.show(_page());
    expect(find.text(_send), findsNothing);
    await screen.tap(find.text('Contact support'));
    expect(screen.routes.visited, [const AppDestination.support()]);
  }, environment: _noNumber);

  testScreen('a merchant has nothing to apply for', (screen) async {
    _shop(screen);
    await signInMerchant(screen);
    await screen.show(_page());
    expect(find.text('You are a merchant already'), findsOneWidget);
    expect(find.byType(AppField), findsNothing);
  });

  testScreen('the details of an account leave with it, and what was done with them', (screen) async {
    _shop(screen);
    await signInCustomer(screen);
    await screen.show(_page());
    await screen.tap(find.text(_send));
    expect(find.text('Send the message in WhatsApp'), findsOneWidget);
    screen.api.reply('POST', '/client/auth/logout', null);
    await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
    await screen.settle();
    expect(_typed(screen, 'First name'), isEmpty);
    expect(_typed(screen, 'Email address'), isEmpty);
    await screen.tap(find.text('Sign in'));
    expect(screen.routes.visited, [const AppDestination.signIn()]);
  });
}
