import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/presentation/notification_preferences_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'preferences_answers.dart';

const _shape = 'Enter an amount';
const _note = 'Leave empty to turn the alert off.';
final _field = find.byType(TextField);

Widget _page() => const NotificationPreferencesPage();

Future<void> _prepare(LiveScreen screen, {String? threshold = '100.0000'}) async {
  screen.api.reply('GET', preferences, preferencesJson(threshold: threshold));
  await screen.signIn(AccountFamily.client);
}

bool _isOn(LiveScreen screen, String title) =>
    screen.tester.widget<SwitchRow>(find.widgetWithText(SwitchRow, title)).on;

String _amount(LiveScreen screen) => screen.tester.widget<TextField>(_field).controller!.text;

bool _hasFocus(LiveScreen screen) => screen.tester.widget<TextField>(_field).focusNode!.hasFocus;

void main() {
  setUpAll(loadAppFont);

  screenPictures('alerts_settings', prepare: _prepare, page: _page, height: 948);

  testScreen('has a spoken name of its own, since the inbox has the same title', (screen) async {
    final semantics = screen.tester.ensureSemantics();
    await _prepare(screen);
    await screen.show(_page());
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.semantics.byLabel('Notification settings'), isSemantics(namesRoute: true, isHeader: true));
    semantics.dispose();
  });

  screenPictures(
    'alerts_settings_refused',
    prepare: (screen) async {
      await _prepare(screen);
      screen.api.problem(
        'PUT',
        preferences,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'events.0.event', code: 'unknown_event')],
      );
    },
    page: _page,
    after: (screen) async {
      await screen.tap(find.text('Low wallet balance'));
      await screen.type(_field, '12.34567');
    },
    height: 948,
  );

  screenPictures(
    'alerts_settings_loading',
    prepare: (screen) async {
      screen.api.on('GET', preferences, (_) => Completer<FakeReply>().future);
      await screen.signIn(AccountFamily.client);
    },
    page: _page,
    height: 948,
  );

  screenPictures(
    'alerts_settings_amount',
    prepare: (screen) => _prepare(screen, threshold: null),
    page: _page,
    after: (screen) async {
      await screen.type(_field, '12.34567');
      await screen.tap(find.text('Save'));
    },
  );

  testScreen('a switch moves at once and sends only itself', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final answer = Completer<FakeReply>();
    screen.api.on('PUT', preferences, (_) => answer.future);
    await screen.tap(find.text('Announcements'));
    expect(_isOn(screen, 'Announcements'), isTrue);
    answer.complete(FakeReply(200, preferencesJson(email: {'broadcast.announcement': true})));
    await screen.settle();
    expect(_isOn(screen, 'Announcements'), isTrue);
    expect(savesOf(screen), [
      {
        'events': [
          {'event': 'broadcast.announcement', 'email': true},
        ],
      },
    ]);
  });

  testScreen('what moves while a save is on its way goes with the next one', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final first = Completer<FakeReply>();
    screen.api
      ..on('PUT', preferences, (_) => first.future)
      ..reply(
        'PUT',
        preferences,
        preferencesJson(email: {'order.failed': false, 'invoice.paid': false, 'order.completed': true}),
      );
    await screen.tap(find.text('Order completed'));
    await screen.tap(find.text('Order failed'));
    await screen.tap(find.text('Invoice paid'));
    await screen.tap(find.text('Order completed'));
    expect(savesOf(screen), hasLength(1));
    first.complete(FakeReply(200, preferencesJson(email: {'order.completed': false})));
    await screen.settle();
    expect(savesOf(screen).skip(1), [
      {
        'events': [
          {'event': 'invoice.paid', 'email': false},
          {'event': 'order.completed', 'email': true},
          {'event': 'order.failed', 'email': false},
        ],
      },
    ]);
    expect(
      [
        for (final title in ['Order completed', 'Order failed', 'Invoice paid']) _isOn(screen, title),
      ],
      [true, false, false],
    );
  });

  testScreen('a switch that could not be saved goes back and says so', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    screen.api.on('PUT', preferences, (_) => FakeReply.unreachable());
    await screen.tap(find.text('Order completed'));
    expect(_isOn(screen, 'Order completed'), isTrue);
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
    // And it can be tried again.
    screen.api.reply('PUT', preferences, preferencesJson(email: {'order.completed': false}));
    await screen.tap(find.text('Order completed'));
    expect(_isOn(screen, 'Order completed'), isFalse);
    expect(savesOf(screen), hasLength(2));
  });

  testScreen('a refused switch says it in its own row until the next save', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    screen.api
      ..problem(
        'PUT',
        preferences,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'events.0.event', code: 'unknown_event')],
      )
      ..reply('PUT', preferences, preferencesJson(email: {'broadcast.announcement': true}));
    await screen.tap(find.text('Invoice paid'));
    final refusal = find.text('This event is not available.');
    expect(_isOn(screen, 'Invoice paid'), isTrue);
    expect(
      screen.tester.getTopLeft(refusal).dy,
      inExclusiveRange(
        screen.tester.getBottomLeft(find.widgetWithText(SwitchRow, 'Invoice paid')).dy - 1,
        screen.tester.getTopLeft(find.widgetWithText(SwitchRow, 'Order completed')).dy,
      ),
    );
    await screen.tap(find.text('Announcements'));
    expect(refusal, findsNothing);
  });

  testScreen('a refused switch that is moved back sends nothing and still says why', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final answer = Completer<FakeReply>();
    screen.api.on('PUT', preferences, (_) => answer.future);
    await screen.tap(find.text('Order failed'));
    await screen.tap(find.text('Order failed'));
    answer.complete(problemReply(422, 'VALIDATION_FAILED', errors: [(field: 'events.0.event', code: 'unknown_event')]));
    await screen.pass();
    expect(savesOf(screen), hasLength(1));
    expect(find.text('This event is not available.'), findsOneWidget);
    expect(_isOn(screen, 'Order failed'), isTrue);
  });

  testScreen('what is refused stays told while something else is saved', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final amount = Completer<FakeReply>();
    final off = Completer<FakeReply>();
    screen.api
      ..on('PUT', preferences, (_) => amount.future)
      ..on('PUT', preferences, (_) => off.future)
      ..reply('PUT', preferences, preferencesJson(threshold: '50.0000'));
    await screen.type(_field, '7');
    await screen.tap(find.text('Save'));
    await screen.tap(find.text('Order failed'));
    amount.complete(problemReply(422, 'VALIDATION_FAILED', errors: [(field: 'lowBalanceThreshold', code: 'invalid')]));
    await screen.pass();
    expect(savesOf(screen), hasLength(2));
    expect(find.text(_note), findsNothing);
    await screen.type(_field, '50');
    await screen.tap(find.text('Save'));
    off.complete(problemReply(422, 'VALIDATION_FAILED', errors: [(field: 'events.0.event', code: 'unknown_event')]));
    await screen.pass();
    expect(savesOf(screen), hasLength(3));
    expect(find.text(_note), findsOneWidget);
    expect(find.text('This event is not available.'), findsOneWidget);
    expect((_amount(screen), _isOn(screen, 'Order failed')), ('50.00', true));
  });

  testScreen('what moved last is saved although the page is closed, and a failure is told', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final first = Completer<FakeReply>();
    screen.api
      ..on('PUT', preferences, (_) => first.future)
      ..on('PUT', preferences, (_) => FakeReply.unreachable());
    await screen.tap(find.text('Order completed'));
    await screen.tap(find.text('Order failed'));
    await screen.show(const SizedBox());
    first.complete(FakeReply(200, preferencesJson(email: {'order.completed': false})));
    await screen.pass();
    expect(savesOf(screen).last, {
      'events': [
        {'event': 'order.failed', 'email': false},
      ],
    });
    expect(find.text('The last change to your notification settings was not saved.'), findsOneWidget);
  });

  testScreen('a page that is opened again sends after what the closed one still sends', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final first = Completer<FakeReply>();
    screen.api
      ..on('PUT', preferences, (_) => first.future)
      ..reply('PUT', preferences, preferencesJson(email: {'order.completed': false, 'order.failed': false}))
      ..reply(
        'PUT',
        preferences,
        preferencesJson(email: {'order.completed': false, 'order.failed': false, 'service.price_changed': false}),
      );
    await screen.tap(find.text('Order completed'));
    await screen.tap(find.text('Order failed'));
    await screen.show(const SizedBox());
    await screen.show(_page());
    await screen.tap(find.text('Price changes'));
    first.complete(FakeReply(200, preferencesJson(email: {'order.completed': false})));
    await screen.pass();
    expect(
      [for (final body in savesOf(screen)) (body! as Map<String, Object?>)['events']],
      [
        for (final event in ['order.completed', 'order.failed', 'service.price_changed'])
          [
            {'event': event, 'email': false},
          ],
      ],
    );
    expect(_isOn(screen, 'Price changes'), isFalse);
  });

  testScreen('nothing more is saved after the account is signed out', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final first = Completer<FakeReply>();
    screen.api
      ..on('PUT', preferences, (_) => first.future)
      ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await screen.tap(find.text('Order completed'));
    await screen.tap(find.text('Order failed'));
    unawaited(screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.pass();
    first.complete(FakeReply(200, preferencesJson(email: {'order.completed': false})));
    await screen.settle();
    expect(savesOf(screen), hasLength(1));
    expect(find.byType(SwitchRow), findsNothing);
  });

  testScreen('the amount is saved with its button, once', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    expect(_amount(screen), '100.00');
    expect(find.text('Save'), findsNothing);
    await screen.type(_field, '50');
    final answer = Completer<FakeReply>();
    screen.api.on('PUT', preferences, (_) => answer.future);
    await screen.tap(find.text('Save'));
    await screen.tester.testTextInput.receiveAction(TextInputAction.done);
    await screen.pass();
    answer.complete(FakeReply(200, preferencesJson(threshold: '50.0000')));
    await screen.pass();
    expect(savesOf(screen), [
      {'lowBalanceThreshold': '50.0000'},
    ]);
    expect((_amount(screen), _hasFocus(screen)), ('50.00', false));
    expect(find.text('Notification settings saved'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
  });

  testScreen('a switch right after the amount does not send the old amount again', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final answer = Completer<FakeReply>();
    screen.api
      ..on('PUT', preferences, (_) => answer.future)
      ..reply('PUT', preferences, preferencesJson(threshold: '50.0000', email: {'order.failed': false}));
    await screen.type(_field, '50');
    await screen.tap(find.text('Save'));
    await screen.tap(find.text('Order failed'));
    answer.complete(FakeReply(200, preferencesJson(threshold: '50.0000')));
    await screen.settle();
    expect(savesOf(screen), [
      {'lowBalanceThreshold': '50.0000'},
      {
        'events': [
          {'event': 'order.failed', 'email': false},
        ],
      },
    ]);
    expect((_amount(screen), _isOn(screen, 'Order failed')), ('50.00', false));
  });

  testScreen('an empty amount turns the alert off', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    screen.api.reply('PUT', preferences, preferencesJson(threshold: null));
    await screen.type(_field, '');
    await screen.tester.testTextInput.receiveAction(TextInputAction.done);
    await screen.pass();
    expect(savesOf(screen), [
      {'lowBalanceThreshold': null},
    ]);
    expect(find.text('Off'), findsOneWidget);
  });

  testScreen('a wrong amount is not sent and does not hold a switch back', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    await screen.type(_field, '12.34567');
    await screen.tap(find.text('Save'));
    expect(find.textContaining(_shape), findsOneWidget);
    expect((savesOf(screen).length, _hasFocus(screen)), (0, true));
    screen.api.reply('PUT', preferences, preferencesJson(email: {'order.failed': false}));
    await screen.tap(find.text('Order failed'));
    expect(savesOf(screen), [
      {
        'events': [
          {'event': 'order.failed', 'email': false},
        ],
      },
    ]);
    expect((_amount(screen), _isOn(screen, 'Order failed')), ('12.34567', false));
    expect(find.textContaining(_shape), findsOneWidget);
    // Back at what is saved there is nothing left to refuse.
    await screen.type(_field, '100');
    await screen.settle();
    expect(find.textContaining(_shape), findsNothing);
    expect(find.text('Save'), findsNothing);
  });

  testScreen('the keyboard stays open until the amount is saved', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    final answer = Completer<FakeReply>();
    screen.api.on('PUT', preferences, (_) => answer.future);
    await screen.type(_field, '50');
    await screen.tester.testTextInput.receiveAction(TextInputAction.done);
    await screen.pass();
    expect((savesOf(screen).length, _hasFocus(screen)), (1, true));
    answer.complete(FakeReply(200, preferencesJson(threshold: '50.0000')));
    await screen.settle();
    expect(_hasFocus(screen), isFalse);
  });

  testScreen('an amount the API refuses says why under the field', (screen) async {
    await _prepare(screen);
    await screen.show(_page());
    screen.api.problem(
      'PUT',
      preferences,
      422,
      'VALIDATION_FAILED',
      errors: [(field: 'lowBalanceThreshold', code: 'invalid')],
    );
    await screen.type(_field, '7');
    await screen.tap(find.text('Save'));
    expect(find.text(_note), findsNothing);
    expect((_amount(screen), _hasFocus(screen)), ('7', true));
    expect(find.text('Save'), findsOneWidget);
  });

  testScreen('an amount that was changed elsewhere is taken over unless one is typed', (screen) async {
    await _prepare(screen, threshold: null);
    await screen.show(_page());
    screen.api
      ..reply('PUT', preferences, preferencesJson(threshold: '20.5000', email: {'order.failed': false}))
      ..reply('PUT', preferences, preferencesJson(threshold: '30.0000'));
    await screen.tap(find.text('Order failed'));
    expect(_amount(screen), '20.50');
    await screen.type(_field, '9');
    await screen.tap(find.text('Order failed'));
    expect(_amount(screen), '9');
  });

  testScreen('settings that could not be read are read again', (screen) async {
    screen.api.on('GET', preferences, (_) => FakeReply.unreachable());
    await screen.signIn(AccountFamily.client);
    await screen.show(_page());
    expect(_field, findsNothing);
    screen.api.reply('GET', preferences, preferencesJson());
    await screen.tap(find.text('Try again'));
    await screen.settle();
    expect(_amount(screen), '100.00');
  });

  testScreen('a customer is told that there is nothing to set, and nothing is asked', (screen) async {
    await screen.signIn(AccountFamily.store);
    await screen.show(_page());
    expect(find.text('Nothing to set here'), findsOneWidget);
    await screen.tap(find.text('Go to my account'));
    expect(screen.routes.replaced, [const AppDestination.account()]);
    expect(screen.api.sent('GET', preferences), isEmpty);
  });
}
