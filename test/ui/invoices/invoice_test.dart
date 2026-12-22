import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/device/file_choice.dart';
import 'package:imei_hub/app/ui/motion/drawn_icon.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/invoices/presentation/invoice_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:material_ui/material_ui.dart' show TextField;

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../common/helpers.dart';
import '../common/on_its_side.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'invoice_data.dart';

const _path = '/client/invoices/{id}';
const _receiptPath = '/client/invoices/{id}/receipt';

/// A merchant who looks at an invoice that answers with [detail].
Future<void> _signIn(LiveScreen screen, Map<String, Object?> detail) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..reply('GET', '/client/payment-methods', [instaPay, bankTransfer, card])
    ..reply('GET', _path, detail);
  await screen.signIn(AccountFamily.client);
}

Future<void> _open(LiveScreen screen, Map<String, Object?> detail) async {
  await _signIn(screen, detail);
  await screen.show(const InvoicePage(1042));
}

/// Brings a receipt that the shop stores.
Future<void> _addReceipt(LiveScreen screen) async {
  screen.files.files = [receiptFile];
  screen.api.reply('POST', '/client/files', storedReceipt);
  await screen.tap(find.text('Choose file'));
  await screen.settle();
}

AppButton _button(WidgetTester tester, String label) => tester.widget(find.widgetWithText(AppButton, label));

/// Lets the time of a timer go by between two frames. A request that starts inside a frame would fail in the test's own checks.
Future<void> _wait(LiveScreen screen, Duration time) async {
  await screen.tester.binding.delayed(time);
  await screen.pass();
}

Future<void> _pull(LiveScreen screen) async {
  await screen.tester.fling(find.byType(SingleChildScrollView).first, const Offset(0, 400), 1000);
  await screen.settle();
}

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'money_pay_invoice',
    prepare: (screen) => _signIn(screen, invoiceDetail()),
    page: () => const InvoicePage(1042),
  );

  screenPictures(
    'money_pay_invoice_receipt',
    prepare: (screen) => _signIn(screen, invoiceDetail()),
    page: () => const InvoicePage(1042),
    after: (screen) async {
      await _addReceipt(screen);
      screen.api.problem('POST', _receiptPath, 422, 'VALIDATION_FAILED', errors: [(field: 'reference', code: 'taken')]);
      await screen.type(find.byType(EditableText), 'IPN 77120');
      await screen.tap(find.text('Send receipt'));
    },
  );

  screenPictures(
    'money_pay_invoice_rejected',
    prepare: (screen) => _signIn(
      screen,
      invoiceDetail(
        invoice: {
          'gateway': null,
          'kind': 'manual',
          'description': 'Server credits, October',
          'dueAt': '2026-11-23T10:00:00.000Z',
        },
        payments: [payment(status: 'rejected', receipt: 9101)],
        instructions: null,
      ),
    ),
    page: () => const InvoicePage(1042),
    height: 1400,
  );

  screenPictures(
    'money_pay_invoice_online',
    prepare: (screen) => _signIn(screen, onlineInvoice()),
    page: () => const InvoicePage(1042),
    after: (screen) => screen.tap(find.text('Check again')),
  );

  screenPictures(
    'money_pay_invoice_paid',
    prepare: (screen) => _signIn(
      screen,
      invoiceDetail(
        invoice: {
          'status': 'paid',
          'fee': '1.5000',
          'netAmount': '48.5000',
          'paidAt': '2026-11-09T12:00:00.000Z',
          'pdfFileId': 77,
        },
        payments: [payment(status: 'approved', reference: 'IPN77120', receipt: 9101)],
        instructions: null,
      ),
    ),
    page: () => const InvoicePage(1042),
  );

  screenPictures(
    'money_pay_invoice_not_found',
    prepare: (screen) async {
      screen.api.problem('GET', _path, 404, 'NOT_FOUND');
      await screen.signIn(AccountFamily.client);
    },
    page: () => const InvoicePage(1042),
  );

  testScreen('copies the transfer details and says so for a moment', (screen) async {
    final copied = <Object?>[];
    screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text']);
      return null;
    });
    addTearDown(
      () => screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _open(screen, invoiceDetail());
    await screen.tap(find.text('Copy instructions'));
    expect(copied, [instructions]);
    expect(find.text('Copied'), findsOneWidget);
    await screen.pass(8000);
    expect(find.text('Copy instructions'), findsOneWidget);
  });

  testScreen('sends the file and the reference, then says that the receipt is being checked', (screen) async {
    await _open(screen, invoiceDetail());
    expect(_button(screen.tester, 'Add your receipt to continue').onTap, isNull);
    await _addReceipt(screen);
    expect(find.text('receipt.pdf'), findsOneWidget);
    expect(find.text('Ready to send'), findsOneWidget);
    await screen.type(find.byType(EditableText), ' IPN 77120 ');
    final answer = Completer<FakeReply>();
    screen.api
      ..on('POST', _receiptPath, (_) => answer.future)
      ..reply('GET', _path, invoiceDetail(payments: [payment(status: 'pending', receipt: 9001)], instructions: null));
    await screen.tap(find.text('Send receipt'));
    expect(_button(screen.tester, 'Send receipt').busy, isTrue);
    await screen.tester.tap(find.widgetWithText(AppButton, 'Send receipt'), warnIfMissed: false);
    await screen.tester.tap(find.bySemanticsLabel('Remove file'), warnIfMissed: false);
    answer.complete(FakeReply(201, payment(status: 'pending', receipt: 9001)));
    await screen.settle();
    final sent = screen.api.sent('POST', _receiptPath).single;
    expect(sent.path, '/client/invoices/1042/receipt');
    expect(sent.body, {'fileId': 9001, 'reference': 'IPN 77120'});
    expect(find.text('Receipt sent'), findsOneWidget);
    expect(find.text('We are checking your receipt'), findsOneWidget);
    expect(find.text('In review'), findsNWidgets(2));
    expect(find.text('Send the amount'), findsNothing);
  });

  testScreen('takes a photo, and lets it go again', (screen) async {
    await _open(screen, invoiceDetail());
    screen.files.photo = receiptFile;
    screen.api.reply('POST', '/client/files', storedReceipt);
    await screen.tap(find.text('Take a photo'));
    await screen.settle();
    expect(find.text('Send receipt'), findsOneWidget);
    await screen.tap(find.bySemanticsLabel('Remove file'));
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Add your receipt to continue'), findsOneWidget);
  });

  testScreen('an upload on its way can be stopped, and its late answer changes nothing', (screen) async {
    await _open(screen, invoiceDetail());
    final answer = Completer<FakeReply>();
    screen.files.files = [receiptFile];
    screen.api.on('POST', '/client/files', (_) => answer.future);
    await screen.tap(find.text('Choose file'));
    expect(find.text('receipt.pdf'), findsOneWidget);
    expect(find.textContaining('Uploading… '), findsOneWidget);
    expect(_button(screen.tester, 'Uploading your receipt').onTap, isNull);
    await screen.tap(find.bySemanticsLabel('Remove file'));
    expect(find.text('Choose file'), findsOneWidget);
    answer.complete(FakeReply(201, storedReceipt));
    await screen.settle();
    expect(find.text('Choose file'), findsOneWidget);
    expect(find.text('Add your receipt to continue'), findsOneWidget);
  });

  testScreen('a camera that is refused leads to the settings', (screen) async {
    await _open(screen, invoiceDetail());
    screen.files.failure = const ChoiceFailure(ChoiceProblem.cameraRefused);
    await screen.tap(find.text('Take a photo'));
    expect(find.text('IMEI-HUB may not use the camera.'), findsOneWidget);
    await screen.tap(find.text('Settings'));
    expect(screen.phone.settingsOpened, 1);
  });

  testScreen('a file of another kind is refused before it is sent, a failed upload is tried again', (screen) async {
    await _open(screen, invoiceDetail());
    screen.files.files = [notesFile];
    await screen.tap(find.text('Choose file'));
    await screen.settle();
    expect(screen.api.sent('POST', '/client/files'), isEmpty);
    expect(find.text('Upload a PDF, JPEG or PNG file.'), findsOneWidget);
    expect(find.text('Take a photo'), findsOneWidget);

    screen.files.files = [receiptFile];
    screen.api
      ..on('POST', '/client/files', (_) => FakeReply.unreachable())
      ..reply('POST', '/client/files', storedReceipt);
    await screen.tap(find.text('Choose file'));
    await screen.settle();
    expect(find.text('Add your receipt to continue'), findsOneWidget);
    await screen.tap(find.bySemanticsLabel('Try again'));
    await screen.settle();
    expect(screen.api.sent('POST', '/client/files'), hasLength(2));
    expect(find.text('Ready to send'), findsOneWidget);
  });

  testScreen('a refused reference gets the focus, and its sentence goes with the next letter', (screen) async {
    await _open(screen, invoiceDetail());
    await _addReceipt(screen);
    final answer = Completer<FakeReply>();
    screen.api.on('POST', _receiptPath, (_) => answer.future);
    await screen.type(find.byType(EditableText), 'IPN77120');
    await screen.tap(find.text('Send receipt'));
    EditableText field() => screen.tester.widget(find.byType(EditableText));
    // The answer takes its time: the field is locked by then.
    expect(field().focusNode.canRequestFocus, isFalse);
    answer.complete(problemReply(422, 'VALIDATION_FAILED', errors: [(field: 'reference', code: 'taken')]));
    await screen.settle();
    expect(field().focusNode.hasFocus, isTrue);
    expect(find.textContaining('already'), findsOneWidget);
    await screen.type(find.byType(EditableText), 'IPN77121');
    await screen.settle();
    expect(find.textContaining('already'), findsNothing);
    expect(find.text('Ready to send'), findsOneWidget);
  });

  for (final (size, keyboard) in onItsSide) {
    testScreen('the reference and why it was refused stay in sight on a phone ${size.width.toInt()} wide', size: size, (
      screen,
    ) async {
      await _signIn(screen, invoiceDetail());
      await showOnItsSide(screen, const InvoicePage(1042));
      await _addReceipt(screen);
      screen.api.problem('POST', _receiptPath, 422, 'VALIDATION_FAILED', errors: [(field: 'reference', code: 'taken')]);
      await screen.tap(find.byType(EditableText));
      await moveKeyboard(screen, keyboard);
      expectInSight(screen.tester, find.byType(TextField));

      await screen.type(find.byType(EditableText), 'IPN 77120');
      await moveKeyboard(screen, 0);
      await screen.tap(find.text('Send receipt'));
      await moveKeyboard(screen, keyboard);
      expectInSight(screen.tester, find.byType(TextField));
      expectInSight(screen.tester, find.textContaining('already'));
    });
  }

  testScreen('an invoice that moved on says why the receipt was refused and shows what it is now', (screen) async {
    await _open(screen, invoiceDetail());
    await _addReceipt(screen);
    screen.api
      ..problem('POST', _receiptPath, 409, 'CONFLICT')
      ..reply('GET', _path, invoiceDetail(invoice: {'status': 'void'}, instructions: null));
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(find.textContaining('A receipt cannot be added now.'), findsOneWidget);
    expect(find.text('This invoice was voided'), findsOneWidget);
    expect(find.text('Send receipt'), findsNothing);
  });

  testScreen('a receipt that could not be sent stays, and is sent again', (screen) async {
    await _open(screen, invoiceDetail());
    await _addReceipt(screen);
    screen.api
      ..on('POST', _receiptPath, (_) => FakeReply.unreachable())
      ..reply('POST', _receiptPath, payment(status: 'pending', receipt: 9001))
      // Nobody knows whether it arrived, so the invoice is read again: it did not.
      ..reply('GET', _path, invoiceDetail())
      ..reply('GET', _path, invoiceDetail(payments: [payment(status: 'pending', receipt: 9001)], instructions: null));
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(find.text('Ready to send'), findsOneWidget);
    expect(find.textContaining('Could not reach the server.'), findsOneWidget);
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(find.text('We are checking your receipt'), findsOneWidget);
  });

  testScreen('a receipt whose answer was lost shows as sent when the invoice has it', (screen) async {
    await _open(screen, invoiceDetail());
    await _addReceipt(screen);
    screen.api
      ..on('POST', _receiptPath, (_) => FakeReply.unreachable())
      ..reply('GET', _path, invoiceDetail(payments: [payment(status: 'pending', receipt: 9001)], instructions: null));
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(find.text('We are checking your receipt'), findsOneWidget);
    expect(find.text('Send receipt'), findsNothing);
    expect(screen.api.sent('POST', _receiptPath), hasLength(1));
  });

  testScreen('an old failure goes once the invoice itself shows the receipt', (screen) async {
    await _open(screen, invoiceDetail());
    await _addReceipt(screen);
    screen.api
      ..on('POST', _receiptPath, (_) => FakeReply.unreachable())
      ..problem('GET', _path, 500, 'INTERNAL_ERROR')
      ..reply('GET', _path, invoiceDetail(payments: [payment(status: 'pending', receipt: 9001)], instructions: null));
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

  testScreen('whoever has paid online is not asked to pay again while the payment waits', (screen) async {
    await _open(screen, {
      ...onlineInvoice(),
      'payments': [payment()],
    });
    expect(find.text('Payment received'), findsOneWidget);
    expect(find.text('Your wallet is credited as soon as the payment is confirmed.'), findsOneWidget);
    expect(find.text('In review'), findsNWidgets(2));
    expect(find.text('Finish your payment'), findsNothing);
    expect(find.text('Continue to payment'), findsNothing);
  });

  for (final (what, invoice, title, text) in [
    (
      'an online payment that was rejected is not called a receipt',
      invoiceDetail(
        invoice: {'status': 'void'},
        payments: [payment(status: 'rejected')],
        instructions: null,
      ),
      'Your payment was rejected',
      'Nothing was added to your wallet. If you sent the money, contact support.',
    ),
    (
      'a receipt whose rejection ended the invoice is told',
      invoiceDetail(
        invoice: {'status': 'void'},
        payments: [payment(status: 'rejected', receipt: 9001)],
        instructions: null,
      ),
      'Your receipt was rejected',
      'Nothing was added to your wallet. If you sent the money, contact support.',
    ),
    (
      'an invoice that is still open after a rejected online payment can be paid again',
      invoiceDetail(payments: [payment(status: 'rejected')]),
      'Your last payment was rejected',
      'You can pay this invoice again.',
    ),
  ]) {
    testScreen(what, (screen) async {
      await _open(screen, invoice);
      expect(find.text(title), findsOneWidget);
      expect(find.text(text), findsOneWidget);
      expect(find.textContaining('was rejected'), findsOneWidget);
    });
  }

  for (final (end, payments, mark) in [
    ('that was voided has no mark of a refusal', <Map<String, Object?>>[], false),
    ('whose receipt was rejected keeps its mark', [payment(status: 'rejected', receipt: 9001)], true),
  ]) {
    testScreen('the ring of an invoice $end', (screen) async {
      await _open(screen, invoiceDetail(invoice: {'status': 'void'}, payments: payments, instructions: null));
      expect(screen.tester.widget<OrderOrbit>(find.byType(OrderOrbit)).mark, mark);
    });
  }

  testScreen('a second quick tap on Try again leaves one box of each kind', (screen) async {
    await _open(screen, invoiceDetail());
    screen.files.files = [receiptFile];
    screen.api.on('POST', '/client/files', (_) => FakeReply.unreachable());
    await screen.tap(find.text('Choose file'));
    await screen.settle();
    for (var tap = 0; tap < 2; tap++) {
      await screen.tester.tap(find.bySemanticsLabel('Try again').last);
      // The try is seen on its way, fails at once, and the next tap comes while the box before is still fading.
      await screen.tester.pump();
      await screen.tester.runAsync(pumpEventQueue);
      await screen.tester.pump(const Duration(milliseconds: 20));
      await screen.tester.pump(const Duration(milliseconds: 40));
    }
    expect(screen.tester.takeException(), isNull);
    expect(screen.api.sent('POST', '/client/files'), hasLength(3));
  });

  testScreen('the check of a finished upload draws itself', (screen) async {
    await _open(screen, invoiceDetail());
    await _addReceipt(screen);
    expect(find.descendant(of: find.byType(ReceiptBox), matching: find.byType(DrawnIcon)), findsOneWidget);
  });

  testScreen('a receipt that staff reject later leaves an empty form for another one', (screen) async {
    await _open(screen, invoiceDetail());
    await _addReceipt(screen);
    await screen.type(find.byType(EditableText), 'IPN77120');
    screen.api
      ..reply('POST', _receiptPath, payment(status: 'pending', receipt: 9001))
      ..reply('GET', _path, invoiceDetail(payments: [payment(status: 'pending', receipt: 9001)], instructions: null))
      ..reply('GET', _path, invoiceDetail(payments: [payment(status: 'rejected', receipt: 9001)]));
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(find.text('We are checking your receipt'), findsOneWidget);
    await _pull(screen);
    expect(find.text('Your receipt was rejected'), findsOneWidget);
    expect(find.text('Choose file'), findsOneWidget);
    expect(find.text('IPN77120'), findsNothing);
    expect(find.text('Add your receipt to continue'), findsOneWidget);
  });

  testScreen('an invoice without a method asks for it, shows its details and sends it', (screen) async {
    await _open(screen, invoiceDetail(invoice: {'gateway': null, 'kind': 'manual'}, instructions: null));
    await _addReceipt(screen);
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(screen.api.sent('POST', _receiptPath), isEmpty);
    expect(find.text('Choose the payment method you used.'), findsOneWidget);
    await screen.tap(find.text('Choose a method'));
    await screen.settle();
    await screen.tap(find.text('Bank transfer'));
    await screen.settle();
    expect(find.text('Choose the payment method you used.'), findsNothing);
    expect(find.text('IBAN JO94 CBJO 0010 0000 0000 0131 000302'), findsOneWidget);
    // The shop changes the details while the page is open.
    screen.api.reply('GET', '/client/payment-methods', [
      {...bankTransfer, 'instructions': 'IBAN of another bank'},
    ]);
    await screen.tester.runAsync(screen.container.read(paymentMethodsProvider.notifier).refresh);
    await screen.settle();
    expect(find.text('IBAN of another bank'), findsOneWidget);
    screen.api.reply('POST', _receiptPath, payment(status: 'pending', receipt: 9001));
    await screen.tap(find.text('Send receipt'));
    await screen.settle();
    expect(screen.api.sent('POST', _receiptPath).single.body, {'fileId': 9001, 'gatewayId': 3});
  });

  testScreen('opens the payment page, follows the payment and shows that it arrived', (screen) async {
    await _open(screen, onlineInvoice());
    final felt = recordHaptics(screen.tester);
    OrbitStage ring() => screen.tester.widget<OrderOrbit>(find.byType(OrderOrbit)).stage;
    expect(ring(), OrbitStage.pending);
    expect(find.text('Finish your payment'), findsOneWidget);
    await screen.tap(find.text('Continue to payment'));
    expect(screen.app.launcher.tabs, [Uri.parse('https://pay.example/checkout/1042')]);
    expect(find.text('Confirming your payment'), findsOneWidget);
    int reads() => screen.api.sent('GET', _path).length;

    // Nothing is asked while the payment page covers the app.
    final activity = screen.container.read(appActiveProvider.notifier)..report(active: false);
    await _wait(screen, const Duration(seconds: 20));
    expect(reads(), 1);
    activity.report(active: true);
    await _wait(screen, Duration.zero);
    expect(reads(), 2);
    expect(find.text('Confirming your payment'), findsOneWidget);

    screen.api.reply(
      'GET',
      _path,
      invoiceDetail(invoice: {'status': 'paid', 'paidAt': '2026-11-09T17:45:00.000Z'}, instructions: null),
    );
    await _wait(screen, const Duration(seconds: 5));
    await screen.settle();
    expect(find.text('This invoice is paid'), findsOneWidget);
    expect(find.text('Continue to payment'), findsNothing);
    expect(ring(), OrbitStage.completed);
    expect(felt, ['HapticFeedbackType.successNotification']);
    expect(reads(), 3);
    await _wait(screen, const Duration(seconds: 20));
    expect(reads(), 3);
  });

  var now = testNow;
  testScreen('stops asking after two minutes', clock: () => now, (screen) async {
    now = testNow;
    await _open(screen, onlineInvoice());
    await screen.tap(find.text('Check again'));
    await screen.settle();
    expect(find.text('Confirming your payment'), findsOneWidget);
    now = testNow.add(const Duration(minutes: 2));
    await _wait(screen, const Duration(seconds: 5));
    await screen.settle();
    expect(find.text('Still waiting for confirmation'), findsOneWidget);
    await screen.tap(find.text('Check again'));
    await screen.settle();
    expect(find.text('Confirming your payment'), findsOneWidget);
  });

  testScreen('asks no sooner than the shop allows', (screen) async {
    await _open(screen, onlineInvoice());
    await screen.tap(find.text('Check again'));
    screen.api.problem('GET', _path, 429, 'RATE_LIMITED', headers: {'retry-after': '30'});
    await _wait(screen, const Duration(seconds: 5));
    final reads = screen.api.sent('GET', _path).length;
    await _wait(screen, const Duration(seconds: 20));
    expect(screen.api.sent('GET', _path), hasLength(reads));
    await _wait(screen, const Duration(seconds: 10));
    expect(screen.api.sent('GET', _path), hasLength(reads + 1));
  });

  testScreen('a payment page that does not open is told', (screen) async {
    await _open(screen, onlineInvoice());
    screen.app.launcher.succeeds = false;
    await screen.tap(find.text('Continue to payment'));
    expect(find.text('The payment page could not be opened. Try again.'), findsOneWidget);
    expect(find.text('Finish your payment'), findsOneWidget);
  });

  testScreen('an online invoice without a page to pay it on leads to the support', (screen) async {
    await _open(screen, onlineInvoice()..remove('paymentUrl'));
    expect(find.text('The payment page is not available any more'), findsOneWidget);
    await screen.tap(find.text('Contact support'));
    expect(screen.routes.visited, [const AppDestination.newTicket()]);
  });

  testScreen('saves the PDF and the receipt of a payment', (screen) async {
    await _open(
      screen,
      invoiceDetail(
        invoice: {'status': 'paid', 'pdfFileId': 77},
        payments: [payment(status: 'approved', receipt: 9101)],
        instructions: null,
      ),
    );
    screen.api
      ..on('GET', '/client/files/{id}', (_) => FakeReply(302, null, const {'location': 'https://files.example/a'}))
      ..on('GET', '/a', (_) => FakeReply(200, Uint8List(3)));
    await screen.tap(find.text('Invoice as PDF'));
    await screen.settle();
    expect(screen.phone.saved, hasLength(1));
    screen.api.problem('GET', '/client/files/{id}', 404, 'NOT_FOUND');
    await screen.tap(find.text('Save the receipt'));
    await screen.settle();
    expect(screen.phone.saved, hasLength(1));
    expect(screen.api.sent('GET', '/client/files/{id}').last.path, '/client/files/9101');
  });

  testScreen('a status of a later version is told as it is', (screen) async {
    await _open(screen, invoiceDetail(invoice: {'status': 'refunded'}, instructions: null));
    expect(find.text('Unknown'), findsOneWidget);
    expect(find.textContaining('Added to your wallet'), findsNothing);
    expect(find.text('Send receipt'), findsNothing);
    expect(find.text('Continue to payment'), findsNothing);
  });

  testScreen('an invoice of nobody leads to the list, one that could not be read is read again', (screen) async {
    await screen.signIn(AccountFamily.client);
    screen.api
      ..example('GET', '/store/v1/config')
      ..reply('GET', '/client/payment-methods', [instaPay])
      ..on('GET', _path, (_) => FakeReply.unreachable());
    await screen.show(const InvoicePage(1042));
    expect(find.text('You are offline'), findsOneWidget);
    screen.api.reply('GET', _path, invoiceDetail());
    await screen.tap(find.text('Try again'));
    await screen.settle();
    expect(find.text('Send the amount'), findsOneWidget);

    // Offline later on: the invoice stays, and a notice tells.
    screen.api.on('GET', _path, (_) => FakeReply.unreachable());
    await _pull(screen);
    expect(find.text('Send the amount'), findsOneWidget);
    expect(find.textContaining('connection'), findsOneWidget);
  });

  testScreen('an invoice that is not there leads to the list', (screen) async {
    await screen.signIn(AccountFamily.client);
    screen.api.problem('GET', _path, 404, 'NOT_FOUND');
    await screen.show(const InvoicePage(1042));
    await screen.tap(find.text('All invoices'));
    expect(screen.routes.replaced, [const AppDestination.invoices()]);
  });

  testScreen('a sign-out takes the invoice off the screen', (screen) async {
    await _open(screen, invoiceDetail());
    screen.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    unawaited(screen.container.read(sessionControllerProvider.notifier).signOut());
    await screen.settle();
    expect(find.text(instructions), findsNothing);
    expect(find.text(r'$50.00'), findsNothing);
  });

  test('the invoices of these tests are those of the contract', () {
    final example = contractRoute('GET', _path).example! as Map<String, Object?>;
    expect((invoiceDetail()['invoice']! as Map).keys, (example['invoice']! as Map).keys);
    expect(payment().keys, ((example['payments']! as List).single as Map).keys);
  });
}
