import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/presentation/privacy_page.dart';
import 'package:imei_hub/features/account/presentation/privacy_request_card.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _export = '/store/v1/me/data-export';
const _erase = '/store/v1/me/data-delete';

/// The answer to a request in this state.
Map<String, dynamic> _request(String route, {String status = 'open'}) => {
  ...contractRoute('POST', route).example! as Map<String, dynamic>,
  'status': status,
};

/// The shop's settings with these legal documents in force.
Map<String, dynamic> _config({List<String> legal = const ['terms', 'privacy', 'refund']}) => {
  ...contractRoute('GET', '/store/v1/config').example! as Map<String, dynamic>,
  'legalDocuments': [
    for (final type in legal) {'type': type, 'version': '3.2', 'effectiveFrom': '2025-11-22T12:00:00.000Z'},
  ],
};

Future<void> _merchant(LiveScreen screen) async {
  screen.api.reply('GET', '/store/v1/config', _config());
  await screen.signIn(AccountFamily.client);
}

Future<void> _customer(LiveScreen screen) => screen.signIn(AccountFamily.store);

final Finder _askExport = find.text('Request data export');
final Finder _askErasure = find.text('Request deletion');
final Finder _yes = find.text('Yes, request deletion');
final Finder _keep = find.text('Keep my data');

/// These words in the card with this title.
Finder _receiptIn(String title, String words) =>
    find.descendant(of: find.widgetWithText(PrivacyRequestCard, title), matching: find.text(words));

AppButton _button(WidgetTester tester, String label) => tester.widget<AppButton>(find.widgetWithText(AppButton, label));

void main() {
  setUpAll(loadAppFont);

  screenPictures('privacy_merchant', prepare: _merchant, page: () => const PrivacyPage());
  screenPictures('privacy_customer', prepare: _customer, page: () => const PrivacyPage());
  screenPictures(
    'privacy_delete',
    prepare: _customer,
    page: () => const PrivacyPage(),
    after: (screen) => screen.tap(_askErasure),
  );
  screenPictures(
    'privacy_received',
    prepare: (screen) async {
      screen.api
        ..reply('POST', _export, _request(_export))
        ..reply('POST', _erase, _request(_erase, status: 'in_progress'));
      await _customer(screen);
    },
    page: () => const PrivacyPage(),
    after: (screen) async {
      await screen.tap(_askExport);
      await screen.tap(_askErasure);
      await screen.tap(_yes);
    },
  );
  screenPictures(
    'privacy_refused',
    prepare: (screen) async {
      screen.api.on('POST', _export, (_) => FakeReply.unreachable());
      await _customer(screen);
    },
    page: () => const PrivacyPage(),
    after: (screen) => screen.tap(_askExport),
  );

  group('a copy of the data', () {
    testScreen('is asked for once, and the answer takes the place of the button', (screen) async {
      final gate = Completer<FakeReply>();
      screen.api.on('POST', _export, (_) => gate.future);
      await _customer(screen);
      await screen.show(const PrivacyPage());

      await screen.tap(_askExport);
      expect(_button(screen.tester, 'Request data export').busy, isTrue);
      expect(_button(screen.tester, 'Request deletion').busy, isFalse);
      await screen.tap(_askExport);
      expect(screen.api.sent('POST', _export), hasLength(1));

      gate.complete(FakeReply(201, _request(_export)));
      await screen.pass();
      expect(_askExport, findsNothing);
      expect(find.text('Request received: Data export'), findsOneWidget);
      expect(find.text('Received'), findsOneWidget);
      expect(find.text('Nov 6, 2026'), findsOneWidget);
      expect(find.text('Dec 6, 2026'), findsOneWidget);
      expect(_askErasure, findsOneWidget);
    });

    testScreen('can be asked for again after a failure', (screen) async {
      screen.api
        ..on('POST', _export, (_) => FakeReply.unreachable())
        ..reply('POST', _export, _request(_export));
      await _merchant(screen);
      await screen.show(const PrivacyPage());

      await screen.tap(_askExport);
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
      await screen.tap(_askExport);
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsNothing);
      expect(find.text('Request received: Data export'), findsOneWidget);
    });

    for (final (status, word) in [
      ('open', 'Received'),
      ('in_progress', 'In progress'),
      ('completed', 'Completed'),
      ('rejected', 'Rejected'),
    ]) {
      testScreen('says that the request is $status', (screen) async {
        screen.api.reply('POST', _export, _request(_export, status: status));
        await _customer(screen);
        await screen.show(const PrivacyPage());
        await screen.tap(_askExport);
        expect(find.text(word), findsOneWidget);
      });
    }

    testScreen('leaves out a state the app does not know', (screen) async {
      screen.api.reply('POST', _export, _request(_export, status: 'paused'));
      await _customer(screen);
      await screen.show(const PrivacyPage());
      await screen.tap(_askExport);
      expect(find.text('Request received: Data export'), findsOneWidget);
      expect(find.text('Status'), findsNothing);
      expect(find.text('We answer by'), findsOneWidget);
    });
  });

  testScreen('both requests can be on their way, and each answer goes to its own card', (screen) async {
    final (export, erasure) = (Completer<FakeReply>(), Completer<FakeReply>());
    screen.api
      ..on('POST', _export, (_) => export.future)
      ..on('POST', _erase, (_) => erasure.future);
    await _customer(screen);
    await screen.show(const PrivacyPage());
    await screen.tap(_askExport);
    await screen.tap(_askErasure);
    await screen.tap(_yes);

    erasure.complete(FakeReply(201, _request(_erase)));
    await screen.pass();
    expect(_button(screen.tester, 'Request data export').busy, isTrue);
    expect(_receiptIn('Delete my data', 'Request received: Data deletion'), findsOneWidget);

    export.complete(FakeReply(201, _request(_export)));
    await screen.pass();
    expect(_receiptIn('Copy of my data', 'Request received: Data export'), findsOneWidget);
    expect(_receiptIn('Delete my data', 'Request received: Data deletion'), findsOneWidget);
  });

  testScreen('an answer that arrived on another page is there on the way back', (screen) async {
    screen.api.reply('POST', _export, _request(_export));
    await _customer(screen);
    await screen.show(const PrivacyPage());
    final navigator = screen.tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const PrivacyPage())));
    await screen.settle();
    await screen.tap(_askExport);

    navigator.pop();
    await screen.settle();
    expect(find.text('Request received: Data export'), findsOneWidget);
    expect(_askExport, findsNothing);
  });

  group('the erasure', () {
    testScreen('is not asked for when the person keeps the data or closes the sheet', (screen) async {
      await _customer(screen);
      await screen.show(const PrivacyPage());

      await screen.tap(_askErasure);
      await screen.tap(_keep);
      await screen.settle();
      expect(_keep, findsNothing);

      await screen.tap(_askErasure);
      await screen.tester.tapAt(const Offset(200, 60));
      await screen.settle();
      expect(_keep, findsNothing);

      expect(screen.api.sent('POST', _erase), isEmpty);
      expect(_button(screen.tester, 'Request deletion').busy, isFalse);
    });

    testScreen('is asked for after the question; the copy that was asked for stays on screen', (screen) async {
      final gate = Completer<FakeReply>();
      screen.api
        ..reply('POST', _export, _request(_export))
        ..on('POST', _erase, (_) => gate.future);
      await _customer(screen);
      await screen.show(const PrivacyPage());
      await screen.tap(_askExport);

      await screen.tap(_askErasure);
      await screen.tap(_yes);
      await screen.settle();
      expect(_yes, findsNothing);
      expect(_button(screen.tester, 'Request deletion').busy, isTrue);
      expect(find.text('Request received: Data export'), findsOneWidget);

      gate.complete(FakeReply(201, _request(_erase)));
      await screen.pass();
      expect(find.text('Request received: Data deletion'), findsOneWidget);
      expect(find.text('Request received: Data export'), findsOneWidget);
      expect(screen.api.sent('POST', _erase), hasLength(1));
    });

    testScreen('says under its own card why it was refused', (screen) async {
      screen.api
        ..problem('POST', _erase, 409, 'CONFLICT')
        ..problem('POST', _erase, 403, 'CSRF_FAILED');
      await _customer(screen);
      await screen.show(const PrivacyPage());

      await screen.tap(_askErasure);
      await screen.tap(_yes);
      expect(find.text(PrivacyRequestCard.merchantRank), findsOneWidget, reason: 'the account got another rank');
      final card = find.widgetWithText(PrivacyRequestCard, 'Delete my data');
      expect(
        screen.tester.widget<Refusal>(find.descendant(of: card, matching: find.byType(Refusal))).sentence,
        PrivacyRequestCard.merchantRank,
      );
      expect(screen.tester.widget<Refusal>(find.byType(Refusal).first).sentence, isNull);

      await screen.tap(_askErasure);
      await screen.tap(_yes);
      expect(find.text('Your session could not be confirmed. Try again.'), findsOneWidget);
      expect(find.text('Reference: req-1'), findsOneWidget);
    });

    testScreen('is not offered to a merchant, who is led to the support', (screen) async {
      await _merchant(screen);
      await screen.show(const PrivacyPage());
      expect(_askErasure, findsNothing);
      expect(find.text(PrivacyRequestCard.merchantRank), findsOneWidget);
      await screen.tap(find.text('Contact support'));
      expect(screen.routes.visited, [const AppDestination.tickets()]);
    });
  });

  testScreen('the documents in force open as pages, for a merchant', (screen) async {
    await _merchant(screen);
    await screen.show(const PrivacyPage());
    expect(find.text('Refund policy'), findsNothing);
    await screen.tap(find.text('Privacy policy'));
    await screen.tap(find.text('Terms of service'));
    expect(screen.routes.visited, [const AppDestination.sitePage('privacy'), const AppDestination.sitePage('terms')]);
  });

  testScreen('a document that is not in force is left out', (screen) async {
    screen.api.reply('GET', '/store/v1/config', _config(legal: ['privacy']));
    await screen.signIn(AccountFamily.client);
    await screen.show(const PrivacyPage());
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Terms of service'), findsNothing);
  });

  testScreen('the page works without the settings of the shop', (screen) async {
    screen.api
      ..problem('GET', '/store/v1/config', 503, 'MAINTENANCE')
      ..reply('POST', _export, _request(_export));
    await screen.signIn(AccountFamily.client);
    await screen.show(const PrivacyPage());
    expect(find.text('Privacy policy'), findsNothing);
    await screen.tap(_askExport);
    expect(find.text('Request received: Data export'), findsOneWidget);
  });

  testScreen('a yes never counts for the account that signed in behind the question', (screen) async {
    screen.api.reply('POST', '/client/auth/logout', null);
    await _customer(screen);
    await screen.show(const PrivacyPage());
    await screen.tap(_askErasure);

    await screen.tester.runAsync(() async {
      await screen.container.read(sessionControllerProvider.notifier).signOut();
      await screen.app.signIn(AccountFamily.store, account: {'id': 78});
    });
    await screen.pass();
    await screen.tap(_yes);
    expect(_askErasure, findsOneWidget);
    expect(screen.api.sent('POST', _erase), isEmpty);
  });

  testScreen('nothing of an account stays after it signed out', (screen) async {
    screen.api
      ..reply('POST', _export, _request(_export))
      ..reply('POST', '/client/auth/logout', null);
    await _customer(screen);
    await screen.show(const PrivacyPage());
    await screen.tap(_askExport);
    await screen.tap(_askErasure);

    await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.pass();
    await screen.tap(_yes);
    expect(find.text('Copy of my data'), findsNothing);
    expect(screen.api.sent('POST', _erase), isEmpty);

    await screen.signIn(AccountFamily.store, account: {'id': 78});
    await screen.pass();
    expect(find.text('Request received: Data export'), findsNothing);
    expect(_askExport, findsOneWidget);
  });
}
