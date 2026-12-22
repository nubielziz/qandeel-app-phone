import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/notifications/application/preferences_controllers.dart';
import 'package:imei_hub/features/notifications/domain/notification_preferences.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'inbox_harness.dart';

const _path = '/client/notification-preferences';

Map<String, Object?> _json({
  String? threshold = '50.0000',
  Map<String, bool> events = const {'wallet.low_balance': true, 'order.completed': false, 'order.failed': true},
}) => {
  'email': {'address': 'ops@example.com'},
  'lowBalanceThreshold': threshold,
  'events': [
    for (final MapEntry(key: event, value: email) in events.entries) {'event': event, 'label': event, 'email': email},
  ],
};

void main() {
  group('a typed threshold', () {
    test('is off when empty, and an amount of at least zero otherwise', () {
      for (final typed in ['', '  ', '0', '12', '12.5', '123456789012.1234', '\u0661\u0662\u066B\u0665']) {
        expect(checkThreshold(typed), isNull, reason: typed);
      }
      expect(thresholdOf('  '), isNull);
      expect(thresholdOf('0'), const Money.zero('USD'));
      expect(thresholdOf('\u0661\u0662\u066B\u0665'), Money.parse('12.5', 'USD'));
    });

    test('is refused for anything else', () {
      for (final typed in ['-1', '1,000', '.5', '12.', '1.23456', '1234567890123', 'abc']) {
        expect(checkThreshold(typed), const FieldIssue('amount_shape'), reason: typed);
      }
    });
  });

  group('the screen', () {
    late TestApp app;

    setUp(() => app = TestApp());

    ActionState<NotificationPreferences> save() => app.container.read(saveNotificationPreferencesProvider);
    SaveNotificationPreferencesController saver() => app.container.read(saveNotificationPreferencesProvider.notifier);
    NotificationPreferences shown() => app.container.read(notificationPreferencesProvider).requireValue;

    Future<void> open({Map<String, Object?>? preferences}) async {
      app.api.reply('GET', _path, preferences ?? _json());
      await app.signIn(AccountFamily.client);
      app.watch(notificationPreferencesProvider);
      app.watch(saveNotificationPreferencesProvider);
      await pumpEventQueue();
    }

    test('shows the address, the threshold and the events', () async {
      await open();
      expect(shown().emailAddress, 'ops@example.com');
      expect(shown().lowBalanceThreshold, Money.parse('50', 'USD'));
      expect([for (final event in shown().events) event.email], [true, false, true]);
    });

    test('sends nothing when nothing changed', () async {
      await open();
      await saver().save(threshold: '50', email: {'order.completed': false, 'wallet.low_balance': true});
      expect(app.api.sent('PUT', _path), isEmpty);
      expect(save(), isA<ActionIdle<NotificationPreferences>>());
    });

    test('sends the changed switches in list order, without an unchanged threshold, and shows the answer', () async {
      await open();
      final answer = _json(events: {'wallet.low_balance': false, 'order.completed': true, 'order.failed': true});
      app.api.reply('PUT', _path, answer);

      await saver().save(threshold: '50.00', email: {'order.completed': true, 'wallet.low_balance': false});

      expect(app.api.sent('PUT', _path).single.body, {
        'events': [
          {'event': 'wallet.low_balance', 'email': false},
          {'event': 'order.completed', 'email': true},
        ],
      });
      expect(save(), isA<ActionDone<NotificationPreferences>>());
      expect([for (final event in shown().events) event.email], [false, true, true]);
    });

    test('sends a changed threshold alone, and null to turn it off', () async {
      await open();
      app.api.reply('PUT', _path, _json(threshold: '12.5000'));
      await saver().save(threshold: '12.5', email: const {});
      app.api.reply('PUT', _path, _json(threshold: null));
      await saver().save(threshold: '', email: const {});

      expect(
        [for (final request in app.api.sent('PUT', _path)) request.body],
        [
          {'lowBalanceThreshold': '12.5000'},
          {'lowBalanceThreshold': null},
        ],
      );
      expect(shown().lowBalanceThreshold, isNull);
    });

    test('a save whose answer was lost counts when the API has it, and only then', () async {
      await open();
      app.api
        ..on('PUT', _path, (_) => FakeReply.unreachable())
        ..reply('GET', _path, _json(threshold: '12.5000'));
      await saver().save(threshold: '12.5', email: const {});
      expect(save(), isA<ActionDone<NotificationPreferences>>());
      expect(shown().lowBalanceThreshold, Money.parse('12.5', 'USD'));

      await saver().save(threshold: '99', email: const {'order.completed': true});
      expect(save().failure, isA<NetworkFailure>());
      expect(shown().lowBalanceThreshold, Money.parse('12.5', 'USD'));
      expect(app.api.sent('PUT', _path), hasLength(2), reason: 'a write is never repeated');
    });

    test('refuses a threshold that is no amount without a request', () async {
      await open();
      await saver().save(threshold: '1,000', email: const {});
      expect(app.api.sent('PUT', _path), isEmpty);
      expect(
        save().failure,
        isA<ValidationFailure>().having((failure) => failure.fields, 'fields', const [
          FieldFailure(field: 'lowBalanceThreshold', code: 'amount_shape'),
        ]),
      );
    });

    test('gives each refusal of an event by its name, numbered by what was sent', () async {
      await open();
      app.api.problem(
        'PUT',
        _path,
        422,
        'VALIDATION_FAILED',
        errors: [
          (field: 'events.1.event', code: 'unknown_event'),
          (field: 'events.7.email', code: 'invalid_type'),
          (field: 'lowBalanceThreshold', code: 'invalid_format'),
        ],
      );

      await saver().save(threshold: '1', email: {'order.completed': true, 'order.failed': false});

      expect(saver().eventFailures.keys, ['order.failed']);
      expect(saver().eventFailures['order.failed']!.code, 'unknown_event');
      expect((save().failure! as ApiFailure).field('lowBalanceThreshold'), isNotNull);
      expect([for (final event in shown().events) event.email], [true, false, true]);
      saver().reset();
      expect(saver().eventFailures, isEmpty);
    });

    test('of a retail account asks and sends nothing', () async {
      await app.signIn(AccountFamily.store);
      app.watch(notificationPreferencesProvider);
      app.watch(saveNotificationPreferencesProvider);
      await pumpEventQueue();
      final before = app.api.requests.length;

      await saver().save(threshold: '5', email: const {});
      expect(
        app.container.read(notificationPreferencesProvider).error,
        isA<ApiFailure>().having((failure) => failure.code, 'code', 'RANK_NOT_ALLOWED'),
      );
      expect(app.api.requests, hasLength(before));
    });

    test('keeps the answer of a save away from the merchant who signs in meanwhile', () async {
      await open();
      final answer = Completer<FakeReply>();
      app.api.on('PUT', _path, (_) => answer.future);
      final saving = saver().save(threshold: '5', email: const {});
      await pumpEventQueue();

      answerSignOut(app);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      expect(app.container.read(notificationPreferencesProvider).value, isNull);
      app.api.reply('GET', _path, _json(threshold: '1.0000'));
      await app.signIn(AccountFamily.client, account: {'id': 99});
      await pumpEventQueue();

      answer.complete(FakeReply(200, _json(threshold: '5.0000')));
      await saving;
      await pumpEventQueue();
      expect(shown().lowBalanceThreshold, Money.parse('1', 'USD'));
      expect(save(), isA<ActionIdle<NotificationPreferences>>());
    });
  });
}
