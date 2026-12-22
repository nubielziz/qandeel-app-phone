import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';

/// A browser that takes its time to open.
final class _SlowBrowser implements ExternalLauncher {
  final List<Completer<bool>> opened = [];

  @override
  Future<bool> openInBrowserTab(Uri address) {
    opened.add(Completer());
    return opened.last.future;
  }

  @override
  Future<bool> openOutside(Uri address) => throw UnimplementedError();
}

void main() {
  setUpAll(loadAppFont);

  for (final size in [1.0, 2.0]) {
    testScreen('the new state word of a payment fades in where it stays, text $size', text: size, (screen) async {
      final badge = ValueNotifier(const StateBadge('Awaiting payment'));
      addTearDown(badge.dispose);
      final semantics = screen.tester.ensureSemantics();
      await screen.show(
        ValueListenableBuilder(
          valueListenable: badge,
          builder: (_, badge, _) => AppPage(
            child: PaymentHead(
              amount: Money.parse('50.0000', 'USD'),
              line: 'CliQ, manual transfer',
              badge: badge,
              stage: OrbitStage.pending,
            ),
          ),
        ),
      );
      badge.value = const StateBadge('In review');
      await screen.tester.pump();
      await screen.tester.pump(const Duration(milliseconds: 100));
      final during = screen.tester.getTopLeft(find.text('In review'));
      expect(find.text('Awaiting payment'), findsOneWidget);
      expect(spoken('Awaiting payment'), findsNothing);
      await screen.pass(1000);
      expect(find.text('Awaiting payment'), findsNothing);
      expect(screen.tester.getTopLeft(find.text('In review')), during);
      semantics.dispose();
    });
  }

  testWidgets('a second tap before the browser is there opens no second payment page', (tester) async {
    usePhone(tester);
    final browser = _SlowBrowser();
    var followed = 0;
    await tester.pumpWidget(
      themed(
        container: ProviderContainer.test(overrides: [externalLauncherProvider.overrideWithValue(browser)]),
        NoticeHost(
          child: AppPage(
            child: OnlinePaymentButtons(
              page: Uri.parse('https://pay.example/checkout/1042'),
              onOpened: () => followed++,
              onCheck: () async {},
            ),
          ),
        ),
      ),
    );
    Future<void> tap() async {
      await tester.tap(find.text('Continue to payment'));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tap();
    await tap();
    expect(browser.opened, hasLength(1));
    expect(followed, 0);

    browser.opened.single.complete(true);
    await tester.pump();
    expect(followed, 1);
    // Back from the page it can be opened again.
    await tap();
    expect(browser.opened, hasLength(2));
    browser.opened.last.complete(false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(followed, 1);
    expect(find.text('The payment page could not be opened. Try again.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the button that copied the transfer details says so aloud', (tester) async {
    usePhone(tester);
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(themed(const TransferDetails('Example Bank, IBAN 0000')));
    expect(spoken('Cop'), findsNothing);
    await tester.tap(find.text('Copy instructions'));
    await tester.pump();
    expect(spoken('Copied'), findsOne);
    await tester.pumpWidget(const SizedBox());
  });
}
