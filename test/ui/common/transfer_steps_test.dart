import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/launch/external_launcher.dart';
import 'package:material_ui/material_ui.dart';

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

  testWidgets('a second tap before the browser is there opens no second payment page', (tester) async {
    usePhone(tester);
    final browser = _SlowBrowser();
    var followed = 0;
    await tester.pumpWidget(
      themed(
        container: ProviderContainer.test(overrides: [externalLauncherProvider.overrideWithValue(browser)]),
        NoticeHost(
          child: AppPage(
            bottom: OnlinePaymentBar(
              page: Uri.parse('https://pay.example/checkout/1042'),
              onOpened: () => followed++,
              onCheck: () async {},
            ),
            child: const SizedBox.expand(),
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
