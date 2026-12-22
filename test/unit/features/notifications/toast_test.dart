import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/application/toast_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_toast.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/test_app.dart';
import 'inbox_harness.dart';

const _window = Duration(seconds: 3);
const _second = Duration(seconds: 1);

/// The signed-in app on fake time, with the toasts listened to and every one of them written down.
final class _Harness {
  _Harness(this.time) {
    app = TestApp();
    streams = Streams(app);
    app.signIn(AccountFamily.store).ignore();
    settle();
    app.watch(notificationFeedProvider);
    app.container.listen(notificationToastProvider, (_, toast) {
      if (toast != null) shown.add((time.elapsed, toast));
    });
    settle();
  }

  final FakeAsync time;
  late final TestApp app;
  late final Streams streams;
  final shown = <(Duration, NotificationToast)>[];
  var _next = 0;

  void settle() => time.elapse(Duration.zero);
  void wait(Duration duration) => time.elapse(duration);

  /// A new item arrives. Items are numbered from 1.
  void arrive({
    bool live = true,
    String category = 'order',
    String? title,
    String body = 'Done.',
    String? link = '/account/orders',
  }) {
    final id = ++_next;
    streams.created(
      itemJson(id, category: category, title: title, body: body, link: link),
      live: live,
    );
    settle();
  }

  NotificationToastController get controller => app.container.read(notificationToastProvider.notifier);

  void active(bool active) {
    app.container.read(appActiveProvider.notifier).report(active: active);
    settle();
  }

  /// The toasts so far, as one word each: the title of an item, or "3 new".
  List<String> get words => [
    for (final (_, toast) in shown)
      switch (toast) {
        ItemToast(:final title) => title,
        SummaryToast(:final count) => '$count new',
      },
  ];
}

void _run(void Function(_Harness harness) body) => fakeAsync((time) => body(_Harness(time)));

void main() {
  test('shows the first item at once, with its text on one line and its link', () {
    _run((h) {
      h.arrive(body: 'Line one\nLine two');
      final toast = h.shown.single.$2 as ItemToast;
      expect((toast.title, toast.text, toast.link), ('Item 1', 'Line one Line two', '/account/orders'));
      h.wait(_window * 3);
      expect(h.shown, hasLength(1));
      expect(h.time.pendingTimers.where((timer) => timer.duration == _window), isEmpty);
    });
  });

  test('shows an item that was alone in the window at its end', () {
    _run((h) {
      h.arrive();
      h.wait(_second);
      h.arrive();
      h.wait(_window - _second - const Duration(milliseconds: 1));
      expect(h.words, ['Item 1']);
      h.wait(const Duration(milliseconds: 1));
      expect(h.words, ['Item 1', 'Item 2']);
    });
  });

  test('turns several items of a window into one, which opens the next window', () {
    _run((h) {
      for (var i = 0; i < 4; i++) {
        h.arrive();
      }
      expect(h.words, ['Item 1']);
      h.wait(_window);
      expect(h.words, ['Item 1', '3 new']);

      h.arrive();
      expect(h.words, hasLength(2));
      h.wait(_window);
      expect(h.words, ['Item 1', '3 new', 'Item 5']);
    });
  });

  test('never shows two toasts less than a window apart', () {
    _run((h) {
      for (var i = 0; i < 20; i++) {
        h.arrive();
        h.wait(const Duration(milliseconds: 700));
      }
      h.wait(_window * 2);
      expect(h.shown.length, greaterThan(3));
      for (var i = 1; i < h.shown.length; i++) {
        expect(h.shown[i].$1 - h.shown[i - 1].$1, greaterThanOrEqualTo(_window));
      }
    });
  });

  test('gives two equal toasts after each other both', () {
    _run((h) {
      h.arrive(title: 'Same');
      h.wait(_window);
      h.arrive(title: 'Same');
      expect(h.words, ['Same', 'Same']);
    });
  });

  test('has no toast for a repeated item or while the app is away', () {
    _run((h) {
      h.arrive(live: false);
      h.active(false);
      h.arrive();
      h.active(true);
      h.wait(_window);
      expect(h.shown, isEmpty);
    });
  });

  test('forgets what is held when the app is left', () {
    _run((h) {
      h.arrive();
      h.arrive();
      h.active(false);
      h.active(true);
      h.wait(_window * 2);
      expect(h.words, ['Item 1']);
    });
  });

  test('has no toast while the notifications are on screen, and forgets what is held when they open', () {
    _run((h) {
      h.arrive();
      h.arrive();
      h.controller.screenOpened();
      h.arrive();
      h.wait(_window * 2);
      expect(h.words, ['Item 1']);

      h.controller.screenClosed();
      h.arrive();
      expect(h.words, ['Item 1', 'Item 4']);
    });
  });

  test('leaves out what the open screen shows itself, and tells the rest', () {
    _run((h) {
      h.controller.screenOpened(NotificationCategory.order);
      h.arrive();
      h.arrive(category: 'payment');
      expect(h.words, ['Item 2']);

      h.controller.screenClosed(NotificationCategory.order);
      h.wait(_window);
      h.arrive();
      expect(h.words, ['Item 2', 'Item 3']);
    });
  });

  test('forgets what is held of the category of a screen that opens, and keeps the rest', () {
    _run((h) {
      h.arrive(category: 'support');
      h.arrive();
      h.arrive(category: 'payment');
      h.arrive();
      h.controller.screenOpened(NotificationCategory.order);
      h.wait(_window * 2);
      expect(h.words, ['Item 1', 'Item 3']);
    });
  });

  test('stays quiet for one screen while another one that opened closes', () {
    _run((h) {
      // The new screen speaks before the one it covers does.
      h.controller.screenOpened(NotificationCategory.order);
      h.controller.screenOpened(NotificationCategory.billing);
      h.controller.screenClosed(NotificationCategory.order);
      h.arrive(category: 'billing');
      expect(h.words, isEmpty);
      h.arrive();
      expect(h.words, ['Item 2']);
    });
  });

  test('shows nothing when its window ends in the turn in which the session does', () {
    _run((h) {
      // Before the first item, so it runs before the end of the window.
      Timer(_window, () {
        const over = ApiFailure(status: 401, code: ApiCodes.unauthorized);
        h.app.container.read(sessionSignalsProvider).end(over);
      });
      h.arrive();
      h.arrive(title: 'Held');
      h.wait(_window * 2);
      expect(h.words, ['Item 1']);
    });
  });

  test('keeps nothing of an account that signed out', () {
    _run((h) {
      h.arrive(title: 'Private');
      h.arrive(title: 'Held');
      answerSignOut(h.app);
      h.app.container.read(sessionControllerProvider.notifier).signOut().ignore();
      h.settle();
      expect(h.app.container.read(notificationToastProvider), isNull);
      h.wait(_window * 2);
      expect(h.words, ['Private']);

      h.app.signIn(AccountFamily.client, account: {'id': 99}).ignore();
      h.settle();
      h.arrive(title: 'Next');
      expect(h.words, ['Private', 'Next']);
    });
  });
}
