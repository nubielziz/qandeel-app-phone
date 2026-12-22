import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/presentation/top_up_page.dart';
import 'package:material_ui/material_ui.dart' show TextField;

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../common/helpers.dart';
import '../common/on_its_side.dart';
import '../support/live.dart';
import '../support/pump.dart';

const _path = '/store/v1/me/wallet/top-ups/{id}';
const _receiptPath = '/store/v1/me/wallet/top-ups/{id}/receipt';
const _cancelPath = '/store/v1/me/wallet/top-ups/{id}/cancel';
const _filesPath = '/store/v1/files';
const _instructions = 'Send the amount by CliQ to GSMSHOP and write INV-2026-0042 in the note.';

/// The contract's top-up of 50 dollars by CliQ, changed by [changes].
Map<String, Object?> _topUp([Map<String, Object?> changes = const {}]) => {
  ...(contractRoute('GET', _path).example! as Map).cast<String, Object?>(),
  'createdAt': '2026-11-08T09:30:00.000Z',
  ...changes,
};

/// The same without what only a top-up that still waits has.
Map<String, Object?> _closed(String status, [Map<String, Object?> changes = const {}]) =>
    _topUp({'status': status, ...changes})..remove('instructions');

/// The same amount through the page of a payment provider.
Map<String, Object?> _online([Map<String, Object?> changes = const {}]) => _closed('awaiting_payment', {
  'method': {'id': 9, 'code': 'card', 'name': 'Card', 'kind': 'automatic', 'methodType': 'card'},
  'paymentUrl': 'https://pay.example/checkout/42',
  ...changes,
});

Future<void> _signIn(LiveScreen screen, Map<String, Object?> topUp) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..example('GET', '/store/v1/me/wallet/top-up-methods')
    ..reply('GET', _path, topUp);
  await screen.signIn(AccountFamily.store);
}

Future<void> _open(LiveScreen screen, Map<String, Object?> topUp) async {
  await _signIn(screen, topUp);
  await screen.show(const TopUpPage(42));
}

Future<void> _addReceipt(LiveScreen screen) async {
  screen.files.files = [UploadFile(name: 'cliq-receipt.pdf', mimeType: 'application/pdf', bytes: Uint8List(1000))];
  screen.api.example('POST', _filesPath);
  await screen.tap(find.text('Choose file'));
  await screen.settle();
}

/// Lets the time of a timer go by between two frames. A request that starts inside a frame would fail in the test's own checks.
Future<void> _wait(LiveScreen screen, Duration time) async {
  await screen.tester.binding.delayed(time);
  await screen.pass();
}

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'money_pay_top_up',
    prepare: (screen) => _signIn(screen, _topUp({'fee': '1.0000', 'netAmount': '49.0000'})),
    page: () => const TopUpPage(42),
    height: 1000,
  );

  screenPictures(
    'money_pay_top_up_review',
    prepare: (screen) => _signIn(screen, _closed('in_review', {'receiptUploaded': true, 'reference': 'TRX5521'})),
    page: () => const TopUpPage(42),
  );

  screenPictures(
    'money_pay_top_up_rejected',
    prepare: (screen) => _signIn(
      screen,
      _closed('rejected', {'rejectionReason': 'The receipt shows another amount. Send the one of this transfer.'}),
    ),
    page: () => const TopUpPage(42),
  );

  screenPictures(
    'money_pay_top_up_credited',
    prepare: (screen) => _signIn(screen, _closed('credited', {'creditedAt': '2026-11-09T12:00:00.000Z'})),
    page: () => const TopUpPage(42),
  );

  screenPictures(
    'money_pay_top_up_cancel',
    prepare: (screen) => _signIn(screen, _topUp()),
    page: () => const TopUpPage(42),
    after: (screen) => screen.tap(find.text('Cancel top-up')),
  );

  testScreen('sends the receipt once and shows the answer', (screen) async {
    await _open(screen, _topUp());
    expect(find.text(_instructions), findsOneWidget);
    expect(find.text('PDF, JPEG or PNG, up to 5 MB.'), findsOneWidget);
    await _addReceipt(screen);
    await screen.type(find.byType(EditableText), ' TRX 5521 ');
    final answer = Completer<FakeReply>();
    screen.api.on('POST', _receiptPath, (_) => answer.future);
    await screen.tap(find.text('Send receipt'));
    await screen.tester.tap(find.widgetWithText(AppButton, 'Send receipt'), warnIfMissed: false);
    expect(screen.tester.widget<AppButton>(find.widgetWithText(AppButton, 'Cancel top-up')).onTap, isNull);
    answer.complete(FakeReply(200, _closed('in_review', {'receiptUploaded': true, 'reference': 'TRX5521'})));
    await screen.settle();
    final sent = screen.api.sent('POST', _receiptPath).single;
    expect(sent.path, '/store/v1/me/wallet/top-ups/42/receipt');
    expect(sent.body, {'fileId': 9010, 'reference': 'TRX 5521'});
    expect(find.text('Receipt sent'), findsOneWidget);
    expect(find.text('We are checking your receipt'), findsOneWidget);
    expect(find.text('In review'), findsOneWidget);
    expect(find.text('Cancel top-up'), findsNothing);
  });

  testScreen('a file that the shop refuses is told at the file', (screen) async {
    await _open(screen, _topUp());
    await _addReceipt(screen);
    screen.api.problem('POST', _receiptPath, 422, 'VALIDATION_FAILED', errors: [(field: 'fileId', code: 'invalid')]);
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(find.text('We could not use that receipt. Upload it again.'), findsOneWidget);
    await screen.tap(find.bySemanticsLabel('Remove file'));
    await screen.settle();
    expect(find.text('We could not use that receipt. Upload it again.'), findsNothing);
    expect(find.text('Choose file'), findsOneWidget);
  });

  testScreen('a refused reference gets the focus', (screen) async {
    await _open(screen, _topUp());
    await _addReceipt(screen);
    final answer = Completer<FakeReply>();
    screen.api.on('POST', _receiptPath, (_) => answer.future);
    await screen.type(find.byType(EditableText), 'TRX5521');
    await screen.tap(find.text('Send receipt'));
    answer.complete(problemReply(422, 'VALIDATION_FAILED', errors: [(field: 'reference', code: 'taken')]));
    await screen.settle();
    expect(screen.tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    expect(find.text('This reference was already used. Check the reference on your receipt.'), findsOneWidget);
  });

  for (final (size, keyboard) in onItsSide) {
    testScreen('the reference and why it was refused stay in sight on a phone ${size.width.toInt()} wide', size: size, (
      screen,
    ) async {
      await _signIn(screen, _topUp());
      await showOnItsSide(screen, const TopUpPage(42));
      await _addReceipt(screen);
      screen.api.problem('POST', _receiptPath, 422, 'VALIDATION_FAILED', errors: [(field: 'reference', code: 'taken')]);
      await screen.tap(find.byType(EditableText));
      await moveKeyboard(screen, keyboard);
      expectInSight(screen.tester, find.byType(TextField));

      await screen.type(find.byType(EditableText), 'TRX5521');
      await moveKeyboard(screen, 0);
      await screen.tap(find.text('Send receipt'));
      await moveKeyboard(screen, keyboard);
      expectInSight(screen.tester, find.byType(TextField));
      expectInSight(screen.tester, find.textContaining('already'));
    });
  }

  for (final (status, mark) in [('cancelled', false), ('rejected', true)]) {
    testScreen('the ring of a $status top-up ${mark ? 'carries' : 'has no'} mark of a refusal', (screen) async {
      await _open(screen, _closed(status));
      expect(screen.tester.widget<OrderOrbit>(find.byType(OrderOrbit)).mark, mark);
    });
  }

  testScreen('cancels after a question', (screen) async {
    await _open(screen, _topUp());
    await screen.tap(find.text('Cancel top-up'));
    await screen.settle();
    await screen.tap(find.text('Keep it'));
    await screen.settle();
    expect(find.text('Cancel this top-up?'), findsNothing);
    expect(screen.api.sent('POST', _cancelPath), isEmpty);

    await screen.tap(find.text('Cancel top-up'));
    await screen.settle();
    screen.api
      ..on('POST', _cancelPath, (_) => FakeReply.unreachable())
      ..reply('POST', _cancelPath, _closed('cancelled'));
    await screen.tap(find.text('Yes, cancel it'));
    await screen.settle();
    // The question stays with what went wrong, for another try.
    expect(find.text('Cancel this top-up?'), findsOneWidget);
    await screen.tap(find.text('Yes, cancel it'));
    await screen.settle();
    expect(find.text('Cancel this top-up?'), findsNothing);
    expect(find.text('Top-up cancelled'), findsOneWidget);
    expect(find.text('This top-up was cancelled'), findsOneWidget);
    await screen.tap(find.text('Start a new top-up'));
    expect(screen.routes.replaced, [const AppDestination.addFunds()]);
  });

  for (final (reply, told) in [
    (() => FakeReply(200, _closed('cancelled')), 'Top-up cancelled'),
    (FakeReply.unreachable, null),
  ]) {
    testScreen('a question closed too early is still answered: ${told ?? 'not cancelled'}', (screen) async {
      await _open(screen, _topUp());
      await screen.tap(find.text('Cancel top-up'));
      await screen.settle();
      final answer = Completer<FakeReply>();
      screen.api.on('POST', _cancelPath, (_) => answer.future);
      await screen.tap(find.text('Yes, cancel it'));
      await screen.pass();
      Navigator.of(screen.tester.element(find.text('Cancel this top-up?'))).pop();
      await screen.settle();
      expect(find.byType(Notice), findsNothing);
      answer.complete(reply());
      await screen.settle();
      expect(find.byType(Notice), findsOneWidget);
      if (told != null) expect(find.text(told), findsOneWidget);
      expect(find.byType(TopUpPage), findsOneWidget);
    });
  }

  testScreen('the question closes under another page, and that one stays', (screen) async {
    await _open(screen, _topUp());
    await screen.tap(find.text('Cancel top-up'));
    await screen.settle();
    final answer = Completer<FakeReply>();
    screen.api.on('POST', _cancelPath, (_) => answer.future);
    await screen.tap(find.text('Yes, cancel it'));
    await screen.cover();
    answer.complete(FakeReply(200, _closed('cancelled')));
    await screen.settle();
    expect(screen.coveringPage, findsOneWidget);
    expect(find.text('Top-up cancelled'), findsOneWidget);

    await screen.back();
    expect(find.byType(TopUpPage), findsOneWidget);
    expect(find.text('Cancel this top-up?'), findsNothing);
  });

  testScreen('a top-up that moved on cannot be cancelled, and shows what it is now', (screen) async {
    await _open(screen, _topUp());
    await screen.tap(find.text('Cancel top-up'));
    await screen.settle();
    screen.api
      ..problem('POST', _cancelPath, 409, 'INVALID_TRANSITION')
      ..reply('GET', _path, _closed('credited', {'creditedAt': '2026-11-09T12:00:00.000Z'}));
    await screen.tap(find.text('Yes, cancel it'));
    await screen.settle();
    expect(find.text('Cancel this top-up?'), findsNothing);
    expect(find.text('This top-up can no longer be changed.'), findsOneWidget);
    expect(find.text(r'$50.00 was added to your balance on Nov 9, 2026.'), findsOneWidget);
    await screen.tap(find.text('Back to wallet'));
    expect(screen.routes.replaced, [const AppDestination.wallet()]);
  });

  testScreen('an old failure goes once the top-up itself shows the receipt', (screen) async {
    await _open(screen, _topUp());
    await _addReceipt(screen);
    screen.api
      ..on('POST', _receiptPath, (_) => FakeReply.unreachable())
      ..problem('GET', _path, 500, 'INTERNAL_ERROR')
      ..reply('GET', _path, _closed('in_review', {'hasReceipt': true}));
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(find.textContaining('Could not reach the server.'), findsOneWidget);
    expect(find.text('Ready to send'), findsOneWidget);

    // The connection is back, and the page reads itself.
    screen.container.read(appActiveProvider.notifier)
      ..report(active: false)
      ..report(active: true);
    await _wait(screen, const Duration(seconds: 1));
    await screen.settle();
    expect(find.text('We are checking your receipt'), findsOneWidget);
    expect(find.textContaining('Could not reach the server.'), findsNothing);
  });

  testScreen('opens the payment page and follows the payment until it is credited', (screen) async {
    await _open(screen, _online());
    final felt = recordHaptics(screen.tester);
    OrbitStage ring() => screen.tester.widget<OrderOrbit>(find.byType(OrderOrbit)).stage;
    expect(ring(), OrbitStage.pending);
    expect(find.text('Finish your payment'), findsOneWidget);
    expect(find.text('Cancel top-up'), findsNothing);
    final reads = screen.api.sent('GET', _path).length;
    await _wait(screen, const Duration(seconds: 20));
    expect(screen.api.sent('GET', _path), hasLength(reads));

    await screen.tap(find.text('Continue to payment'));
    expect(screen.app.launcher.tabs, [Uri.parse('https://pay.example/checkout/42')]);
    final activity = screen.container.read(appActiveProvider.notifier)..report(active: false);
    await _wait(screen, const Duration(seconds: 1));
    activity.report(active: true);
    await _wait(screen, Duration.zero);
    expect(find.text('Confirming your payment'), findsOneWidget);
    screen.api.reply('GET', _path, _online({'status': 'in_review'})..remove('paymentUrl'));
    await _wait(screen, const Duration(seconds: 5));
    await _wait(screen, Duration.zero);
    await screen.settle();
    expect(find.text('Payment received'), findsOneWidget);
    expect(ring(), OrbitStage.processing);
    expect(felt, isEmpty);

    screen.api.reply('GET', _path, _online({'status': 'credited'})..remove('paymentUrl'));
    await _wait(screen, const Duration(seconds: 15));
    await _wait(screen, Duration.zero);
    await screen.settle();
    expect(find.text('Added to your balance'), findsOneWidget);
    expect(find.text('Credited'), findsOneWidget);
    expect(ring(), OrbitStage.completed);
    expect(felt, ['HapticFeedbackType.successNotification']);
  });

  testScreen('one that was credited before is no news', (screen) async {
    final felt = recordHaptics(screen.tester);
    await _open(screen, _closed('credited'));
    await screen.settle();
    expect(find.text('Credited'), findsOneWidget);
    expect(felt, isEmpty);
    // The ring with its mark tells it: the card does not draw it as news either.
    expect(find.descendant(of: find.byType(StateCard), matching: find.byType(DrawnIcon)), findsNothing);
  });

  testScreen('does not ask to pay again between the news and the top-up itself', (screen) async {
    await _open(screen, _online());
    final again = Completer<FakeReply>();
    final credited = _online({'status': 'credited'})..remove('paymentUrl');
    screen.api
      ..reply('GET', _path, credited)
      ..on('GET', _path, (_) => again.future);
    final reads = screen.api.sent('GET', _path).length;
    await screen.tap(find.text('Continue to payment'));
    await _wait(screen, Duration.zero);
    expect(screen.api.sent('GET', _path), hasLength(reads + 2));
    expect(find.text('Finish your payment'), findsNothing);
    expect(find.text('Confirming your payment'), findsOneWidget);
    again.complete(FakeReply(200, credited));
    await screen.settle();
    expect(find.text('Credited'), findsOneWidget);
  });

  var now = testNow;
  testScreen('stops asking after two minutes, and starts again when asked to', clock: () => now, (screen) async {
    now = testNow;
    await _open(screen, _online());
    await screen.tap(find.text('Check again'));
    await _wait(screen, Duration.zero);
    expect(find.text('Confirming your payment'), findsOneWidget);
    now = testNow.add(const Duration(minutes: 2));
    await _wait(screen, const Duration(seconds: 5));
    await _wait(screen, Duration.zero);
    await screen.settle();
    expect(find.text('Still waiting for confirmation'), findsOneWidget);
    await screen.tap(find.text('Check again'));
    await _wait(screen, Duration.zero);
    expect(find.text('Confirming your payment'), findsOneWidget);
  });

  testScreen('a payment page that is gone leads to a new top-up', (screen) async {
    await _open(screen, _online()..remove('paymentUrl'));
    expect(find.text('The payment page is not available any more'), findsOneWidget);
    await screen.tap(find.text('Start a new top-up'));
    expect(screen.routes.replaced, [const AppDestination.addFunds()]);
  });

  testScreen('a rejected one leads to the support, a status of a later version is told as it is', (screen) async {
    await _open(screen, _closed('rejected', {'rejectionReason': 'Another amount.'}));
    expect(find.text('Another amount.'), findsOneWidget);
    screen.api.reply('GET', _path, _closed('refunded'));
    await screen.tap(find.text('Contact support'));
    expect(screen.routes.visited, [const AppDestination.newTicket()]);
    await screen.tester.fling(find.byType(SingleChildScrollView).first, const Offset(0, 400), 1000);
    await screen.settle();
    expect(find.text('Unknown'), findsOneWidget);
    expect(find.textContaining('added to your balance'), findsNothing);
    expect(find.text('Start a new top-up'), findsNothing);
  });

  testScreen('offline there is a way to try again, and what is there stays', (screen) async {
    await screen.signIn(AccountFamily.store);
    screen.api
      ..example('GET', '/store/v1/config')
      ..example('GET', '/store/v1/me/wallet/top-up-methods')
      ..on('GET', _path, (_) => FakeReply.unreachable());
    await screen.show(const TopUpPage(42));
    expect(find.text('You are offline'), findsOneWidget);
    screen.api.reply('GET', _path, _topUp());
    await screen.tap(find.text('Try again'));
    await screen.settle();
    expect(find.text(_instructions), findsOneWidget);
    screen.api.on('GET', _path, (_) => FakeReply.unreachable());
    await screen.tester.fling(find.byType(SingleChildScrollView).first, const Offset(0, 400), 1000);
    await screen.settle();
    expect(find.text(_instructions), findsOneWidget);
    expect(find.textContaining('connection'), findsOneWidget);
  });

  testScreen('a top-up that is not there leads to the wallet', (screen) async {
    await screen.signIn(AccountFamily.store);
    screen.api.problem('GET', _path, 404, 'NOT_FOUND');
    await screen.show(const TopUpPage(42));
    expect(find.text('We could not find this top-up'), findsOneWidget);
    await screen.tap(find.text('Back to wallet'));
    expect(screen.routes.replaced, [const AppDestination.wallet()]);
  });

  testScreen('a sign-out takes the top-up off the screen', (screen) async {
    await _open(screen, _topUp());
    screen.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
    unawaited(screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.settle();
    expect(find.text(_instructions), findsNothing);
    expect(find.text(r'$50.00'), findsNothing);
  });
}
