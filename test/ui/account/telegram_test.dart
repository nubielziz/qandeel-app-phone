import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/presentation/telegram_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _route = '/client/telegram/link';
const _notYet = 'Not connected yet. Open Telegram and press Start in the chat.';
const _ranOut = 'Your link expired. Make a new one to connect.';
const _start = 'Connect your\naccount to Telegram';

Map<String, Object?> _status({bool linked = false, bool available = true, String? username = 'zain_hub'}) => {
  'available': available,
  'linked': linked,
  'username': linked ? username : null,
  'linkedAt': linked ? '2026-11-08T09:30:00.000Z' : null,
};

Map<String, Object?> _link([String code = 'abc']) => {
  'url': 'https://t.me/imei_hub_bot?start=$code',
  'expiresAt': testNow.add(const Duration(minutes: 10)).toIso8601String(),
};

/// The account with this answer about its chat. The home page knows the bot unless [hasBot] is false.
Future<void> _signIn(LiveScreen screen, Map<String, Object?> status, {bool hasBot = true}) async {
  screen.api
    ..reply('GET', _route, status)
    ..example('GET', '/store/v1/config');
  if (hasBot) {
    screen.api.example('GET', '/store/v1/home-sections');
  } else {
    screen.api.reply('GET', '/store/v1/home-sections', {'sections': <Object>[]});
  }
  await screen.signIn(AccountFamily.store);
}

/// Makes a link, which leads to Telegram.
Future<void> _connect(LiveScreen screen, {String code = 'abc'}) async {
  screen.api.reply('POST', _route, _link(code));
  await screen.tap(find.text('Connect Telegram'));
  await screen.settle();
}

/// The person comes back from the other app.
Future<void> _comeBack(LiveScreen screen) async {
  final activity = screen.container.read(appActiveProvider.notifier)..report(active: false);
  await screen.pass();
  // Outside a call of the tester, `FakeApi` may not check the request that follows.
  await screen.tester.runAsync(() async {
    activity.report(active: true);
    await pumpEventQueue();
  });
  await screen.settle();
}

AppButton _button(WidgetTester tester, String label) => tester.widget<AppButton>(find.widgetWithText(AppButton, label));

void main() {
  setUpAll(loadAppFont);

  screenPictures('two_step_telegram', prepare: (screen) => _signIn(screen, _status()), page: TelegramPage.new);

  screenPictures(
    'two_step_telegram_waiting',
    prepare: (screen) => _signIn(screen, _status()),
    page: TelegramPage.new,
    after: (screen) async {
      await _connect(screen);
      await screen.tap(find.text('I pressed Start'));
    },
  );

  screenPictures(
    'two_step_telegram_expired',
    prepare: (screen) => _signIn(screen, _status()),
    page: TelegramPage.new,
    after: (screen) async {
      screen.api.reply('POST', _route, {
        ..._link(),
        'expiresAt': testNow.add(const Duration(seconds: 1)).toIso8601String(),
      });
      await screen.tap(find.text('Connect Telegram'));
      await screen.pass(3000);
    },
  );

  screenPictures(
    'two_step_telegram_on',
    prepare: (screen) => _signIn(screen, _status(linked: true)),
    page: TelegramPage.new,
  );

  screenPictures(
    'two_step_telegram_ask',
    prepare: (screen) => _signIn(screen, _status(linked: true)),
    page: TelegramPage.new,
    after: (screen) => screen.tap(find.text('Disconnect')),
  );

  screenPictures(
    'two_step_telegram_not_available',
    prepare: (screen) => _signIn(screen, _status(available: false)),
    page: TelegramPage.new,
  );

  group('connect', () {
    testScreen('makes a link and opens it with one press, once', (screen) async {
      await _signIn(screen, _status());
      final answer = Completer<FakeReply>();
      screen.api.on('POST', _route, (_) => answer.future);
      await screen.show(const TelegramPage());
      expect(find.text(_start), findsOneWidget);
      await screen.tap(find.text('Connect Telegram'));
      expect(_button(screen.tester, 'Connect Telegram').busy, isTrue);
      expect(screen.app.launcher.outside, isEmpty);

      answer.complete(FakeReply(201, _link('secret')));
      await screen.settle();
      expect(screen.api.sent('POST', _route), hasLength(1));
      expect(screen.app.launcher.outside.single, Uri.parse('https://t.me/imei_hub_bot?start=secret'));
      expect(find.text('Press Start in Telegram'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
    });

    var now = testNow;
    testScreen('notices the chat when the person comes back, and opens it without the code', clock: () => now, (
      screen,
    ) async {
      await _signIn(screen, _status(), hasBot: false);
      await screen.show(const TelegramPage());
      await _connect(screen);
      screen.api.reply('GET', _route, _status(linked: true));
      now = now.add(const Duration(seconds: 20));
      await _comeBack(screen);
      expect(find.text('Telegram is connected'), findsOneWidget);
      expect(find.text('Connected as @zain_hub\nsince Nov 8, 2026', findRichText: true), findsOneWidget);

      screen.app.launcher.outside.clear();
      await screen.tap(find.text('Open Telegram'));
      expect(screen.app.launcher.outside.single, Uri.parse('https://t.me/imei_hub_bot'));
    });

    testScreen('"I pressed Start" reads it again and says when it is too early', (screen) async {
      await _signIn(screen, _status());
      await screen.show(const TelegramPage());
      await _connect(screen);
      await screen.tap(find.text('I pressed Start'));
      await screen.settle();
      expect(find.text(_notYet), findsOneWidget);

      screen.api.on('GET', _route, (_) => FakeReply.unreachable());
      await screen.tap(find.text('I pressed Start'));
      await screen.settle();
      expect(find.text(_notYet), findsNothing);
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
      expect(find.text('Press Start in Telegram'), findsOneWidget);

      screen.api.reply('GET', _route, _status(linked: true));
      await screen.tap(find.text('I pressed Start'));
      await screen.settle();
      expect(find.text('Telegram is connected'), findsOneWidget);
      expect(find.textContaining('Could not reach'), findsNothing);
    });

    testScreen('opens the same link again, and a new one on request', (screen) async {
      await _signIn(screen, _status());
      await screen.show(const TelegramPage());
      await _connect(screen, code: 'one');
      await screen.tap(find.text('Open Telegram'));
      screen.api.reply('POST', _route, _link('two'));
      await screen.tap(find.text('Make a new link'));
      await screen.settle();
      expect(
        [for (final address in screen.app.launcher.outside) address.queryParameters['start']],
        ['one', 'one', 'two'],
      );
    });

    testScreen('says when Telegram could not be opened, and keeps the link', (screen) async {
      await _signIn(screen, _status());
      await screen.show(const TelegramPage());
      screen.app.launcher.succeeds = false;
      await _connect(screen);
      expect(find.text('Telegram could not be opened.'), findsOneWidget);
      screen.app.launcher.succeeds = true;
      await screen.tap(find.text('Open Telegram'));
      await screen.settle();
      expect(find.text('Telegram could not be opened.'), findsNothing);
    });

    testScreen('a refused link stays a sentence over the button', (screen) async {
      await _signIn(screen, _status());
      screen.api.problem('POST', _route, 429, 'RATE_LIMITED');
      await screen.show(const TelegramPage());
      await screen.tap(find.text('Connect Telegram'));
      await screen.settle();
      expect(screen.app.launcher.outside, isEmpty);
      expect(find.textContaining('Too many'), findsOneWidget);
      expect(_button(screen.tester, 'Connect Telegram').onTap, isNotNull);
    });

    testScreen('a refusal goes with the state it belongs to', (screen) async {
      await _signIn(screen, _status());
      await screen.show(const TelegramPage());
      await _connect(screen);
      screen.api.problem('POST', _route, 429, 'RATE_LIMITED');
      await screen.tap(find.text('Make a new link'));
      await screen.settle();
      expect(find.textContaining('Too many'), findsOneWidget);
      expect(find.text('Press Start in Telegram'), findsOneWidget, reason: 'the first link still works');

      screen.api.reply('GET', _route, _status(linked: true));
      await screen.tap(find.text('I pressed Start'));
      await screen.settle();
      expect(find.text('Telegram is connected'), findsOneWidget);
      expect(find.textContaining('Too many'), findsNothing);
    });

    testScreen('knows the bot of a link from an earlier visit', (screen) async {
      await _signIn(screen, _status(), hasBot: false);
      await screen.show(const TelegramPage());
      // As the account page under it does.
      screen.container.listen(telegramProvider, (_, _) {});
      await _connect(screen);
      await screen.show(const SizedBox());
      await screen.show(const TelegramPage());
      expect(find.text('Press Start in Telegram'), findsOneWidget);
      screen.api.reply('GET', _route, _status(linked: true));
      await screen.tap(find.text('I pressed Start'));
      await screen.settle();
      await screen.tap(find.text('Open Telegram'));
      expect(screen.app.launcher.outside.last, Uri.parse('https://t.me/imei_hub_bot'));
    });

    testScreen('a link that runs out leads to a new one', (screen) async {
      await _signIn(screen, _status());
      await screen.show(const TelegramPage());
      await _connect(screen);
      expect(find.text(_ranOut), findsNothing);
      await screen.tester.pump(const Duration(minutes: 10, seconds: 1));
      await screen.settle();
      expect(find.text(_ranOut), findsOneWidget);
      expect(find.text(_start), findsOneWidget);
      await _connect(screen, code: 'new');
      expect(find.text(_ranOut), findsNothing);
      expect(screen.app.launcher.outside.last.queryParameters['start'], 'new');
    });
  });

  group('connected', () {
    testScreen('opens the bot of the shop', (screen) async {
      await _signIn(screen, _status(linked: true));
      await screen.show(const TelegramPage());
      await screen.tap(find.text('Open Telegram'));
      expect(screen.app.launcher.outside.single, Uri.parse('https://t.me/ExampleShopBot'));
    });

    testScreen('has no button for a bot nobody names', (screen) async {
      await _signIn(screen, _status(linked: true, username: null), hasBot: false);
      await screen.show(const TelegramPage());
      expect(find.text('Open Telegram'), findsNothing);
      expect(find.text('Connected since Nov 8, 2026', findRichText: true), findsOneWidget);
      expect(find.text('Disconnect'), findsOneWidget);
    });

    testScreen('asks before it disconnects', (screen) async {
      await _signIn(screen, _status(linked: true));
      await screen.show(const TelegramPage());
      await screen.tap(find.text('Disconnect'));
      await screen.tap(find.text('Keep it connected'));
      await screen.settle();
      expect(screen.api.sent('DELETE', _route), isEmpty);
      expect(find.text('Telegram is connected'), findsOneWidget);

      screen.api.reply('DELETE', _route, null);
      await screen.tap(find.text('Disconnect'));
      await screen.tap(find.text('Yes, disconnect'));
      await screen.settle();
      expect(screen.api.sent('DELETE', _route), hasLength(1));
      expect(find.text('Telegram disconnected'), findsOneWidget);
      expect(find.text(_start), findsOneWidget);
    });

    testScreen('stays connected when that failed', (screen) async {
      await _signIn(screen, _status(linked: true));
      screen.api.on('DELETE', _route, (_) => FakeReply.unreachable());
      await screen.show(const TelegramPage());
      await screen.tap(find.text('Disconnect'));
      await screen.tap(find.text('Yes, disconnect'));
      await screen.settle();
      expect(find.text('Telegram is connected'), findsOneWidget);
      expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
      expect(find.text('Telegram disconnected'), findsNothing);
    });
  });

  testScreen('tries again when Telegram is not available', (screen) async {
    screen.api.on('GET', _route, (_) => FakeReply.unreachable());
    await screen.signIn(AccountFamily.store);
    await screen.show(const TelegramPage());
    expect(find.text('Telegram is not available'), findsOneWidget);
    expect(find.text('Connect Telegram'), findsNothing);
    screen.api.reply('GET', _route, _status());
    await screen.tap(find.text('Try again'));
    await screen.settle();
    expect(find.text('Connect Telegram'), findsOneWidget);
  });

  testScreen('works for a merchant', (screen) async {
    screen.api
      ..reply('GET', _route, _status())
      ..example('GET', '/store/v1/config')
      ..example('GET', '/store/v1/home-sections');
    await screen.signIn(AccountFamily.client);
    await screen.show(const TelegramPage());
    await _connect(screen);
    expect(find.text('Press Start in Telegram'), findsOneWidget);
  });
}
