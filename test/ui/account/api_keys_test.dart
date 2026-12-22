import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/account/presentation/api_keys_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'profile_support.dart';

const _route = '/client/api-keys';

/// The key of the official example with other values.
Map<String, Object?> _key(int id, [Map<String, Object?> changes = const {}]) => {
  ...(contractRoute('GET', _route).example! as List).first as Map<String, dynamic>,
  'id': id,
  ...changes,
};

/// The two keys of the design.
final _keys = [
  _key(2, const {
    'name': 'Repair desk',
    'prefix': 'gsm_7kQ2',
    'allowedIps': ['203.0.113.10'],
    'lastUsedAt': '2026-11-09T10:41:00.000Z',
    'lastUsedIp': '203.0.113.10',
    'createdAt': '2025-03-14T09:30:00.000Z',
  }),
  _key(1, const {
    'name': 'Old website',
    'lastUsedAt': '2026-06-11T08:00:00.000Z',
    'revokedAt': '2026-06-12T08:00:00.000Z',
  }),
];

/// A key that is over and one that was never used.
final _otherKeys = [
  _key(3, const {
    'name': 'Workshop computer on the second floor',
    'allowedIps': ['203.0.113.10', '198.51.100.0/24', '2001:db8:85a3::8a2e:370:7334'],
    'expiresAt': '2026-10-31T00:00:00.000Z',
    'rateLimitPerMin': 1200,
  }),
  _key(4, const {'name': 'Test', 'allowedIps': <String>[], 'lastUsedAt': null, 'lastUsedIp': ''}),
];

void _answer(LiveScreen screen, List<Map<String, Object?>> keys, {int? total}) =>
    screen.api.reply('GET', _route, keys, headers: {'x-total-count': '${total ?? keys.length}'});

Finder _button(String label) => find.widgetWithText(AppButton, label);

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'profile_api_keys',
    prepare: (screen) async {
      _answer(screen, _keys);
      await signInMerchant(screen);
    },
    page: () => const ApiKeysPage(),
    height: 1104,
  );

  screenPictures(
    'profile_api_keys_expired',
    prepare: (screen) async {
      _answer(screen, _otherKeys);
      await signInMerchant(screen);
    },
    page: () => const ApiKeysPage(),
    height: 1320,
  );

  screenPictures(
    'profile_api_keys_empty',
    prepare: (screen) async {
      _answer(screen, const []);
      await signInMerchant(screen);
    },
    page: () => const ApiKeysPage(),
  );

  screenPictures(
    'profile_api_keys_failed',
    prepare: (screen) async {
      screen.api.on('GET', _route, (_) => FakeReply.unreachable());
      await signInMerchant(screen);
    },
    page: () => const ApiKeysPage(),
  );

  testScreen('shows only the name of a revoked key', (screen) async {
    _answer(screen, _keys);
    await signInMerchant(screen);
    await screen.show(const ApiKeysPage());
    expect(find.text('gsm_7kQ2…'), findsOneWidget);
    expect(find.text('gsm_Qx4f…'), findsNothing);
    expect(find.text('Last used Jun 11, 2026'), findsOneWidget);
  });

  testScreen('says what a key may do that was never used and is not limited', (screen) async {
    _answer(screen, _otherKeys);
    await signInMerchant(screen);
    await screen.show(const ApiKeysPage());
    expect(find.text('Expired'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Any address'), findsOneWidget);
    expect(find.text('Never used'), findsOneWidget);
    expect(find.text('No expiry'), findsOneWidget);
    expect(find.text('1,200 requests per minute'), findsOneWidget);
    expect(find.text('Last used from'), findsOneWidget, reason: 'only the key that was used has an address');
  });

  testScreen('copies the username', (screen) async {
    final copied = <Object?>[];
    screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text']);
      return null;
    });
    _answer(screen, _keys);
    await signInMerchant(screen);
    await screen.show(const ApiKeysPage());
    final button = find.bySemanticsLabel('Copy username');
    await screen.tester.ensureVisible(button);
    // Its margin reaches over the line of the content, and takes the tap there too.
    await screen.tester.tapAt(screen.tester.getRect(button).centerRight - const Offset(2, 0));
    await screen.pass();
    expect(copied, ['zainmobilehub']);
    expect(find.text('Username copied'), findsOneWidget);
  });

  testScreen('reads the next page at the end of the list', (screen) async {
    _answer(screen, [
      for (var id = 1; id <= 25; id++) _key(id, {'name': 'Key $id'}),
    ], total: 26);
    _answer(screen, [
      _key(26, const {'name': 'Key 26'}),
    ], total: 26);
    await signInMerchant(screen);
    await screen.show(const ApiKeysPage());
    expect(find.text('Key 26'), findsNothing);
    for (var i = 0; i < 12; i++) {
      await screen.tester.drag(find.byType(ApiKeysPage), const Offset(0, -900));
      await screen.pass();
    }
    expect(find.text('Key 26'), findsOneWidget);
    expect(screen.api.sent('GET', _route).last.uri.queryParameters, containsPair('_start', '25'));
  });

  testScreen('tries again after a failure', (screen) async {
    // A read is repeated twice by itself.
    for (var i = 0; i < 3; i++) {
      screen.api.on('GET', _route, (_) => FakeReply.unreachable());
    }
    _answer(screen, _keys);
    await signInMerchant(screen);
    await screen.show(const ApiKeysPage());
    expect(find.text('Using your key'), findsNothing);
    await screen.tap(_button('Try again'));
    await screen.settle();
    expect(find.text('Repair desk'), findsOneWidget);
  });

  testScreen('keeps the keys when reading them again fails', (screen) async {
    _answer(screen, _keys);
    screen.api.on('GET', _route, (_) => FakeReply.unreachable());
    await signInMerchant(screen);
    await screen.show(const ApiKeysPage());
    await screen.tester.drag(find.byType(ApiKeysPage), const Offset(0, 400));
    await screen.settle();
    expect(screen.api.sent('GET', _route).length, greaterThan(1));
    expect(find.text('Could not reach the server. Check your connection and try again.'), findsOneWidget);
    expect(find.text('Repair desk'), findsOneWidget);
  });

  group('"Contact us"', () {
    testScreen('opens a chat with the team that names the account', (screen) async {
      _answer(screen, const []);
      await signInMerchant(screen);
      await screen.show(const ApiKeysPage());
      await screen.tap(_button('Contact us'));
      final chat = screen.app.launcher.outside.single;
      expect(chat.host, 'wa.me');
      expect(chat.queryParameters['text'], 'Hello, I need help with the API keys of my account zainmobilehub.');
      expect(screen.routes.visited, isEmpty);
    });

    testScreen('leads to the support when the chat does not open', (screen) async {
      _answer(screen, const []);
      await signInMerchant(screen);
      screen.app.launcher.succeeds = false;
      await screen.show(const ApiKeysPage());
      await screen.tap(_button('Contact us'));
      expect(screen.routes.visited, const [AppDestination.support()]);
    });

    testScreen('leads to the support when the team has no number', environment: const {'MERCHANT_WHATSAPP': ''}, (
      screen,
    ) async {
      _answer(screen, const []);
      await signInMerchant(screen);
      await screen.show(const ApiKeysPage());
      await screen.tap(_button('Contact us'));
      expect(screen.app.launcher.outside, isEmpty);
      expect(screen.routes.visited, const [AppDestination.support()]);
    });
  });

  testScreen('asks nothing for a customer, whose account has no keys', (screen) async {
    await signInCustomer(screen);
    await screen.show(const ApiKeysPage());
    expect(find.text('For merchant accounts'), findsOneWidget);
    expect(screen.api.sent('GET', _route), isEmpty);
  });

  testScreen('shows nothing of the account after a sign-out', (screen) async {
    _answer(screen, _keys);
    await signInMerchant(screen);
    screen.api.reply('POST', '/client/auth/logout', null);
    await screen.show(const ApiKeysPage());
    await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.pass();
    expect(find.text('Repair desk'), findsNothing);
    expect(find.text('zainmobilehub'), findsNothing);
  });
}
