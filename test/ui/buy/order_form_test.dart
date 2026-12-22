import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/pay_guard.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_page.dart';
import 'package:imei_hub/features/checkout/presentation/purchase_parts.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'merchant_answers.dart';
import 'quick_taps.dart';

const _filesRoute = '/client/files';
const _continue = 'Continue to payment';
const _filled = OrderFormPage(serviceId: serviceId, imei: imei);
const _other = '490154203237518';

/// A service that asks for a quantity, a choice, a text and a file.
final _long = serviceAnswer(
  fields: [
    field('model', 'Model', type: 'select', options: ['iPhone 15', 'iPhone 16']),
    field('serial', 'Serial number', type: 'serial', main: true),
  ],
  changes: {'type': 'file', 'minQty': 1, 'maxQty': 50, 'info': 'Send the backup of the phone as one archive.'},
);

final _fileOnly = serviceAnswer(fields: const [], changes: {'type': 'file'});
final _backup = UploadFile(name: 'backup.bin', mimeType: 'application/octet-stream', bytes: Uint8List(2048));

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(AppField)),
  matching: find.byType(TextField),
);

Future<void> _toReview(LiveScreen screen) => screen.tap(find.text(_continue));

/// The form of [page] on its review.
Future<void> _showReview(LiveScreen screen, {String available = '3193.8500'}) async {
  await merchantWith(screen, available: available);
  await screen.show(_filled);
  await _toReview(screen);
}

/// Pays as someone does who has seen the amount.
Future<void> _pay(LiveScreen screen, [String total = r'$0.47']) async {
  await screen.pass(PayGuard.quiet.inMilliseconds);
  await screen.tap(find.text('Pay $total'));
}

/// Pays, and nobody hears whether it worked.
Future<void> _loseAnswer(LiveScreen screen) async {
  await _showReview(screen);
  screen.api.on('POST', ordersRoute, (_) => FakeReply.unreachable());
  await _pay(screen);
}

Future<void> _chooseFile(LiveScreen screen) async {
  await screen.tap(find.text('Choose a file'));
  await screen.tap(find.text('Choose a file').last);
  // The sheet slides away.
  await screen.pass();
}

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    screenPictures('buy_merchant_details', prepare: merchantWith, page: () => _filled);

    screenPictures(
      'buy_merchant_details_refused',
      prepare: (screen) => merchantWith(screen, service: _long),
      page: () => const OrderFormPage(serviceId: serviceId),
      after: (screen) async {
        screen.files.files = [_backup];
        screen.api.reply('POST', _filesRoute, {
          ...contractRoute('POST', _filesRoute).example! as Map<String, dynamic>,
          'filename': 'backup.bin',
          'size': 2048,
        });
        await _chooseFile(screen);
        await screen.type(_field('Quantity'), '80');
        await screen.type(_field('Serial number'), 'F2');
        await screen.tap(find.text(_continue));
      },
      height: 1040,
    );

    screenPictures('buy_merchant_review', prepare: carefulMerchant, page: () => _filled, after: _toReview);

    screenPictures(
      'buy_merchant_review_price_changed',
      prepare: (screen) async {
        await merchantWith(screen, available: '0.5000');
        screen.api
          ..reply('GET', serviceRoute, serviceAnswer(price: '0.5200'))
          ..problem(
            'POST',
            ordersRoute,
            409,
            'PRICE_CHANGED',
            extensions: {'listedPrice': '0.4700', 'currentPrice': '0.5200'},
          );
      },
      page: () => _filled,
      after: (screen) async {
        await _toReview(screen);
        await _pay(screen);
      },
    );

    screenPictures(
      'buy_merchant_form_loading',
      prepare: (screen) => merchantWith(screen, read: (_) => Completer<FakeReply>().future),
      page: () => _filled,
    );

    screenPictures(
      'buy_merchant_form_unavailable',
      prepare: (screen) => merchantWith(screen, read: (_) => problemReply(404, 'NOT_FOUND')),
      page: () => _filled,
    );
  });

  group('the details', () {
    testScreen('start with the IMEI and the quantity the page was opened with', (screen) async {
      await merchantWith(screen, service: serviceAnswer(changes: {'minQty': 1, 'maxQty': 10}));
      await screen.show(const OrderFormPage(serviceId: serviceId, imei: imei, quantity: 3));
      expect(find.text('This IMEI is valid.'), findsOneWidget);
      expect(screen.tester.widget<TextField>(_field('Quantity')).controller!.text, '3');
      expect(find.text('Your price per unit'), findsOneWidget);
      expect(find.text(r'$1.41'), findsWidgets);
    });

    testScreen('keep the quantity of the service when the wanted one is not sold', (screen) async {
      await merchantWith(screen, service: serviceAnswer(changes: {'minQty': 2, 'maxQty': 10}));
      await screen.show(const OrderFormPage(serviceId: serviceId, quantity: 50));
      expect(screen.tester.widget<TextField>(_field('Quantity')).controller!.text, '2');
    });

    testScreen('start with the values of an earlier order, as far as the service still takes them', (screen) async {
      await merchantWith(
        screen,
        service: serviceAnswer(
          fields: [
            imeiField,
            field('network', 'Network', type: 'select', options: ['Vodafone UK', 'O2 UK']),
            field('model', 'Model', type: 'select', options: ['iPhone 16']),
            field('remark', 'Remark', required: false),
          ],
          changes: {'minQty': 1, 'maxQty': 10},
        ),
      );
      const earlier = {'imei': imei, 'network': 'O2 UK', 'model': 'iPhone 15', 'gone': 'x', 'remark': 'Blue'};
      await screen.show(const OrderFormPage(serviceId: serviceId, imei: imei, quantity: 3, inputs: earlier));
      final draft = (screen.container.read(orderFormProvider(serviceId)) as OrderFormOpen).draft;
      expect(draft.values, {'imei': imei, 'network': 'O2 UK', 'remark': 'Blue'});
      expect(draft.quantityText, '3');
      expect(find.text('O2 UK'), findsOneWidget);
      expect(screen.tester.widget<TextField>(_field('Remark (optional)')).controller!.text, 'Blue');
    });

    testScreen('put a known IMEI into the box that names the order', (screen) async {
      final second = field('second', 'Second IMEI', type: 'imei', required: false);
      await merchantWith(screen, service: serviceAnswer(fields: [second, imeiField]));
      // Also when the service has given that box another name since the earlier order.
      await screen.show(const OrderFormPage(serviceId: serviceId, imei: imei, inputs: {'device': imei}));
      final draft = (screen.container.read(orderFormProvider(serviceId)) as OrderFormOpen).draft;
      expect(draft.values, {'imei': imei});
    });

    testScreen('say what is missing and lead to the first box, then go on once it is right', (screen) async {
      await merchantWith(screen);
      await screen.show(const OrderFormPage(serviceId: serviceId));
      expect(find.text('This field is required.'), findsNothing);
      await screen.tap(find.text(_continue));
      expect(find.text('This field is required.'), findsOneWidget);
      expect(screen.tester.widget<TextField>(_field('IMEI')).focusNode!.hasFocus, isTrue);
      expect(find.text('Service details'), findsOneWidget);

      await screen.type(_field('IMEI'), imei);
      await screen.pass();
      expect(find.text('This field is required.'), findsNothing);
      await screen.tap(find.text(_continue));
      expect(find.text('Review and pay'), findsOneWidget);
      expect(find.text(imei), findsOneWidget);
    });

    testScreen('change the quantity by one within its rule', (screen) async {
      await merchantWith(screen, service: serviceAnswer(changes: {'minQty': 1, 'maxQty': 3}));
      await screen.show(const OrderFormPage(serviceId: serviceId, imei: imei, quantity: 2));
      await screen.tap(find.bySemanticsLabel('One more'));
      expect(screen.tester.widget<TextField>(_field('Quantity')).controller!.text, '3');
      expect(find.text(r'$1.41'), findsWidgets);
      final more = find.byWidgetPredicate((widget) => widget is AppIconButton && widget.label == 'One more');
      expect(screen.tester.widget<AppIconButton>(more).onTap, isNull);
    });

    testScreen('give a large text the whole width for the name of the service', text: 2, size: smallPhone, (
      screen,
    ) async {
      await merchantWith(screen);
      await screen.show(_filled);
      final head = find.byType(ServiceHead).first;
      final picture = screen.tester.getRect(find.descendant(of: head, matching: find.byType(Plate)));
      final name = screen.tester.getRect(find.descendant(of: head, matching: find.text(serviceName)));
      expect(name.top, greaterThan(picture.bottom));
      expect(name.left, picture.left);
    });

    testScreen('offer the packs of a service that sells only these', (screen) async {
      await merchantWith(
        screen,
        service: serviceAnswer(
          changes: {
            'qtyOptions': [10, 50],
            'minQty': 10,
            'maxQty': 50,
          },
        ),
      );
      await screen.show(_filled);
      await screen.tap(find.bySemanticsLabel('Quantity, 10'));
      await screen.tap(find.text('50'));
      expect(find.text(r'$23.50'), findsWidgets);
    });

    testScreen('show the notes and the lists of the service', (screen) async {
      await merchantWith(
        screen,
        service: serviceAnswer(
          changes: {
            'info': 'Works for every carrier.',
            'options': [
              {'list': 'model', 'value': 'iphone15', 'label': 'iPhone 15'},
              {'list': 'network', 'value': 'att', 'label': 'AT&T USA'},
            ],
          },
        ),
      );
      await screen.show(_filled);
      await screen.tap(find.text('About this service'));
      expect(find.text('Works for every carrier.'), findsOneWidget);
      await screen.tap(find.text('Close'));
      await screen.tap(find.text('Reference lists'));
      expect(find.text('Models'), findsOneWidget);
      expect(find.text('AT&T USA'), findsOneWidget);
      expect(find.text('MEP codes'), findsNothing);
    });
  });

  group('a file', () {
    testScreen('is sent when it is chosen, and goes with the order', (screen) async {
      await merchantWith(screen, service: _fileOnly);
      screen.files.files = [_backup];
      await screen.show(const OrderFormPage(serviceId: serviceId));
      await screen.tap(find.text(_continue));
      expect(find.text('Attach the file this service needs.'), findsOneWidget);

      final answer = Completer<FakeReply>();
      screen.api.on('POST', _filesRoute, (_) => answer.future);
      await _chooseFile(screen);
      expect(find.text('Uploading…'), findsOneWidget);
      expect(find.text('Attach the file this service needs.'), findsNothing);
      await screen.tap(find.text(_continue));
      expect(find.text('Your file is still being uploaded.'), findsOneWidget);
      expect(find.text('Service details'), findsOneWidget);

      answer.complete(FakeReply(201, contractRoute('POST', _filesRoute).example));
      await screen.pass();
      expect(find.text('firmware.bin'), findsWidgets);
      expect(find.text('1 MB'), findsOneWidget);
      await screen.tap(find.text(_continue));
      expect(find.text('Input file'), findsOneWidget);
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen);
      expect(screen.api.sent('POST', ordersRoute).single.body, {'serviceId': serviceId, 'fileId': 9001});
    });

    testScreen('can be taken away again, and says why it was not taken', (screen) async {
      await merchantWith(screen, service: _fileOnly);
      screen.files.files = [UploadFile(name: 'empty.bin', mimeType: '', bytes: Uint8List(0))];
      await screen.show(const OrderFormPage(serviceId: serviceId));
      await _chooseFile(screen);
      expect(find.text('The file is empty. Choose another file.'), findsOneWidget);

      screen.files.files = [_backup];
      screen.api.on('POST', _filesRoute, (_) => FakeReply.unreachable());
      await _chooseFile(screen);
      expect(find.textContaining('Could not reach the server.'), findsOneWidget);

      screen.api.example('POST', _filesRoute);
      await _chooseFile(screen);
      await screen.tap(find.bySemanticsLabel('Remove the file'));
      expect(find.text('Choose a file'), findsOneWidget);
      await screen.tap(find.text(_continue));
      expect(find.text('Attach the file this service needs.'), findsOneWidget);
    });
  });

  group('the review', () {
    testScreen('places the order once, and hands over to the page of the placed order', (screen) async {
      await _showReview(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('POST', ordersRoute, (_) => answer.future);
      await _pay(screen);
      await screen.tester.tap(find.byType(AppButton).last, warnIfMissed: false);
      await screen.pass();
      final sent = screen.api.sent('POST', ordersRoute).single;
      expect(sent.body, {
        'serviceId': serviceId,
        'inputs': {'imei': imei},
      });
      expect(sent.headers['idempotency-key'], isNotEmpty);
      expect(screen.owner.asked, isEmpty);
      expect(screen.routes.placedOrders, isEmpty);

      answer.complete(placedAnswer(sent));
      await screen.pass();
      final (:order, :from) = screen.routes.placedOrders.single;
      expect((order.id, order.service, order.type), (placedId, serviceName, ServiceType.imei));
      expect(from!.size, const Size(380, 56));
    });

    testScreen('asks for the fingerprint first when the person set it so', (screen) async {
      await carefulMerchant(screen);
      await screen.show(_filled);
      await _toReview(screen);
      screen
        ..api.on('POST', ordersRoute, placedAnswer)
        ..owner.answer = OwnerAnswer.dismissed;
      await _pay(screen);
      expect(screen.owner.asked, [r'Pay $0.47']);
      expect(screen.api.sent('POST', ordersRoute), isEmpty);
      screen.owner.answer = OwnerAnswer.confirmed;
      await _pay(screen);
      expect(screen.api.sent('POST', ordersRoute), hasLength(1));
    });

    testScreen('takes a fingerprint only for the price that it was asked for', (screen) async {
      await carefulMerchant(screen);
      await screen.show(_filled);
      await _toReview(screen);
      final question = screen.owner.later = Completer<OwnerAnswer>();
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen);
      expect(screen.owner.asked, [r'Pay $0.47']);

      // The team raises the price while the phone still asks.
      screen.api.reply('GET', serviceRoute, serviceAnswer(price: '0.9900'));
      await screen.tester.runAsync(screen.container.read(orderFormProvider(serviceId).notifier).reload);
      await screen.pass();
      question.complete(OwnerAnswer.confirmed);
      await screen.pass();
      expect(screen.api.sent('POST', ordersRoute), isEmpty);
      expect(
        find.text(r'The price changed from $0.47 to $0.99. Check the new total, then place the order again.'),
        findsOneWidget,
      );

      screen.owner.later = null;
      await _pay(screen, r'$0.99');
      expect(screen.owner.asked.last, r'Pay $0.99');
      expect(screen.api.sent('POST', ordersRoute), hasLength(1));
    });

    testScreen('does not speak of a fingerprint without that setting', (screen) async {
      await _showReview(screen);
      expect(find.text('Confirm with your fingerprint or screen lock'), findsNothing);
      screen.container.read(phoneSettingsProvider.notifier).change((it) => it.copyWith(confirmPayments: true));
      await screen.pass();
      expect(find.text('Confirm with your fingerprint or screen lock'), findsOneWidget);
    });

    testScreen('goes back to the details first, and then out', (screen) async {
      await _showReview(screen);
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      expect(find.text('Service details'), findsOneWidget);
      expect(find.text('This IMEI is valid.').hitTestable(), findsOneWidget);
      expect(
        screen.tester.widget<PopScope<Object?>>(find.byWidgetPredicate((widget) => widget is PopScope)).canPop,
        isTrue,
      );
    });

    testScreen('warns about a low balance without closing the way', (screen) async {
      await _showReview(screen, available: '0.1000');
      expect(find.text('Your available balance is lower than this total.'), findsOneWidget);
      expect(find.text(r'−$0.37'), findsOneWidget);
      await screen.tap(find.text('Add funds'));
      expect(screen.routes.visited, [const AppDestination.addFunds()]);
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen);
      expect(screen.routes.placedOrders, hasLength(1));
    });

    testScreen('does not take an amount off twice that may have been paid already', (screen) async {
      await _showReview(screen);
      expect(find.text('Balance after the order'), findsOneWidget);
      screen.api
        ..on('POST', ordersRoute, (_) => FakeReply.unreachable())
        ..reply('GET', walletRoute, walletAnswer('0.1000'));
      await _pay(screen);
      await screen.pass(1000);
      expect(find.text(r'$0.10'), findsOneWidget);
      expect(find.text('Balance after the order'), findsNothing);
      expect(find.text('Your available balance is lower than this total.'), findsNothing);
    });

    testScreen('still lets order while the wallet cannot be read', (screen) async {
      screen.api
        ..example('GET', '/store/v1/config')
        ..problem('GET', walletRoute, 500, 'INTERNAL_ERROR')
        ..reply('GET', serviceRoute, serviceAnswer());
      await screen.signIn(AccountFamily.client);
      await screen.show(_filled);
      await _toReview(screen);
      expect(find.text('We could not load your balance.'), findsOneWidget);
      expect(find.text('Balance after the order'), findsNothing);
      screen.api.reply('GET', walletRoute, walletAnswer());
      await screen.tap(find.text('Try again'));
      expect(find.text(r'$3,193.85'), findsOneWidget);
      expect(find.text(r'$3,193.38'), findsOneWidget);
    });

    testScreen('keeps a balance hidden that the person hides', (screen) async {
      await _showReview(screen);
      screen.container.read(phoneSettingsProvider.notifier).change((it) => it.copyWith(hideBalance: true));
      await screen.pass();
      expect(find.text(r'$3,193.85'), findsNothing);
      expect(find.text(r'$3,193.38'), findsNothing);
      expect(find.text(r'−$0.47'), findsOneWidget);
    });
  });

  group('quick taps', () {
    for (final still in [false, true]) {
      final how = still ? 'without animations' : 'with animations';
      for (final gaps in [
        for (final gap in [100, 200, 300, 400]) [gap],
        [250, 250, 250, 250, 250],
      ]) {
        testScreen('on "Continue to payment" after ${gaps.join(', ')} ms $how pay nothing', stillMotion: still, (
          screen,
        ) async {
          await merchantWith(screen);
          screen.api.on('POST', ordersRoute, placedAnswer);
          await screen.show(_filled);
          await tapInARow(screen, find.text(_continue), gaps);
          expect(find.text('Review and pay'), findsOneWidget);
          expect(screen.api.sent('POST', ordersRoute), isEmpty);
          expect(screen.routes.placedOrders, isEmpty);
          // From here on one tap is enough.
          await screen.tap(find.text(r'Pay $0.47'));
          expect(screen.api.sent('POST', ordersRoute), hasLength(1));
          expect(screen.routes.placedOrders, hasLength(1));
        });
      }

      testScreen('that come back to the review $how pay nothing', stillMotion: still, (screen) async {
        await _showReview(screen);
        await screen.pass();
        await screen.tester.binding.handlePopRoute();
        await screen.pass(1000);
        await tapInARow(screen, find.text(_continue), [400]);
        expect(screen.api.sent('POST', ordersRoute), isEmpty);
      });
    }

    testScreen('on "Pay" do not take a price that changed meanwhile', (screen) async {
      await _showReview(screen);
      await screen.pass();
      // The first tap reads the price again and sends nothing, because it is another one.
      screen.api
        ..reply('GET', serviceRoute, serviceAnswer(price: '0.5200'))
        ..on('POST', ordersRoute, placedAnswer);
      await tapInARow(screen, find.text(r'Pay $0.47'), [300]);
      expect(find.text(r'Pay $0.52'), findsOneWidget);
      expect(screen.api.sent('POST', ordersRoute), isEmpty);
    });

    testScreen('on "Reload price" do not pay the price that was read', (screen) async {
      await _showReview(screen);
      screen.api.on('GET', serviceRoute, (_) => FakeReply.unreachable());
      await _pay(screen);
      screen.api
        ..reply('GET', serviceRoute, serviceAnswer(price: '0.5200'))
        ..on('POST', ordersRoute, placedAnswer);
      await tapInARow(screen, find.text('Reload price'), [300]);
      expect(find.text(r'Pay $0.52'), findsOneWidget);
      expect(screen.api.sent('POST', ordersRoute), isEmpty);
    });
  });

  group('a refused order', () {
    const priceMoved = r'The price changed from $0.47 to $0.52. Check the new total, then place the order again.';

    void refusePrice(LiveScreen screen) => screen.api.problem(
      'POST',
      ordersRoute,
      409,
      'PRICE_CHANGED',
      extensions: {'listedPrice': '0.4700', 'currentPrice': '0.5200'},
    );

    testScreen('sends nothing when the price went up, names both and is paid at the new one', (screen) async {
      await _showReview(screen);
      screen.api.reply('GET', serviceRoute, serviceAnswer(price: '0.5200'));
      await _pay(screen);
      expect(find.text(priceMoved), findsOneWidget);
      expect(screen.api.sent('POST', ordersRoute), isEmpty);
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen, r'$0.52');
      expect(screen.routes.placedOrders, hasLength(1));
    });

    testScreen('says the same when the API finds the higher price first', (screen) async {
      await _showReview(screen);
      screen.api
        ..reply('GET', serviceRoute, serviceAnswer())
        ..reply('GET', serviceRoute, serviceAnswer(price: '0.5200'));
      refusePrice(screen);
      await _pay(screen);
      expect(find.text(priceMoved), findsOneWidget);
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen, r'$0.52');
      expect(screen.routes.placedOrders, hasLength(1));
    });

    testScreen('reads the price again before anything is paid', (screen) async {
      await _showReview(screen);
      screen.api
        ..reply('GET', serviceRoute, serviceAnswer())
        ..on('GET', serviceRoute, (_) => FakeReply.unreachable());
      refusePrice(screen);
      await _pay(screen);
      expect(find.textContaining(r'The price changed from $0.47 to $0.52. Could not reach'), findsOneWidget);
      screen.api.reply('GET', serviceRoute, serviceAnswer(price: '0.5200'));
      await screen.tap(find.text('Reload price'));
      expect(find.text(r'Pay $0.52'), findsOneWidget);
      expect(screen.api.sent('POST', ordersRoute), hasLength(1));
    });

    testScreen('is not even sent while the price cannot be read', (screen) async {
      await _showReview(screen);
      screen.api.on('GET', serviceRoute, (_) => FakeReply.unreachable());
      await _pay(screen);
      expect(find.textContaining('Could not reach'), findsOneWidget);
      expect(screen.api.sent('POST', ordersRoute), isEmpty);
      screen.api
        ..reply('GET', serviceRoute, serviceAnswer())
        ..on('POST', ordersRoute, placedAnswer);
      await screen.tap(find.text('Reload price'));
      await _pay(screen);
      expect(screen.routes.placedOrders, hasLength(1));
    });

    testScreen('leads to the same order that is already open', (screen) async {
      await _showReview(screen);
      screen.api.problem('POST', ordersRoute, 409, 'DUPLICATE_ORDER', extensions: {'orderId': 2480});
      await _pay(screen);
      await screen.tap(find.text('View order #2480'));
      expect(screen.routes.visited, [const AppDestination.order('2480')]);

      screen.api.problem('POST', ordersRoute, 409, 'DUPLICATE_ORDER');
      await _pay(screen);
      await screen.tap(find.text('View your orders'));
      expect(screen.routes.visited.last, const AppDestination.orders());
    });

    testScreen('leaves the room to the keyboard while the details are corrected', (screen) async {
      await _showReview(screen);
      screen.api.problem('POST', ordersRoute, 409, 'DUPLICATE_ORDER', extensions: {'orderId': 2480});
      await _pay(screen);
      await screen.tester.binding.handlePopRoute();
      await screen.pass();
      final refusal = find.text('You already have an open order for this service and input.').hitTestable();
      expect(refusal, findsOneWidget);

      screen.tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await screen.pass();
      await screen.type(_field('IMEI/SN (optional)'), 'F2LX');
      await screen.pass();
      expect(_field('IMEI/SN (optional)').hitTestable(), findsOneWidget);
      expect(refusal, findsNothing);

      screen.tester.view.resetViewInsets();
      await screen.pass();
      expect(refusal, findsOneWidget);
    }, size: smallPhone);

    testScreen('leads to adding funds when the balance is too low', (screen) async {
      await _showReview(screen);
      screen.api.problem('POST', ordersRoute, 402, 'INSUFFICIENT_FUNDS');
      await _pay(screen);
      expect(
        find.text('Your balance is too low. Add funds to your wallet, then place the order again.'),
        findsOneWidget,
      );
      await screen.tap(find.text('Add funds').last);
      expect(screen.routes.visited, [const AppDestination.addFunds()]);
    });

    testScreen('goes back to the box the shop refused', (screen) async {
      await _showReview(screen);
      screen.api.problem(
        'POST',
        ordersRoute,
        422,
        'VALIDATION_FAILED',
        errors: [(field: 'inputs.sn', code: 'invalid_format')],
      );
      await _pay(screen);
      expect(find.text('Service details'), findsOneWidget);
      expect(find.text('This value is not in the right format.').hitTestable(), findsOneWidget);
      expect(find.text('Check the highlighted fields.'), findsWidgets);
      expect(screen.tester.widget<TextField>(_field('IMEI/SN (optional)')).focusNode!.hasFocus, isTrue);

      await screen.type(_field('IMEI/SN (optional)'), 'F2LX');
      await screen.pass();
      expect(find.text('This value is not in the right format.'), findsNothing);
      expect(find.text('Check the highlighted fields.'), findsNothing);
    });

    testScreen('says any other reason with its reference, and can be sent again', (screen) async {
      await _showReview(screen);
      screen.api.problem('POST', ordersRoute, 409, 'SERVICE_DISABLED');
      await _pay(screen);
      expect(find.text('This service is temporarily unavailable.').hitTestable(), findsOneWidget);
      screen.api.on('POST', ordersRoute, (_) => FakeReply.unreachable());
      await _pay(screen);
      expect(find.textContaining('it may have gone through').hitTestable(), findsOneWidget);
      await screen.tap(find.text('View your orders'));
      expect(screen.routes.visited, const [AppDestination.orders()]);
      final keys = [for (final sent in screen.api.sent('POST', ordersRoute)) sent.headers['idempotency-key']];
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen);
      // What may have reached the shop is sent with the same key.
      expect(screen.api.sent('POST', ordersRoute).last.headers['idempotency-key'], keys.last);
      expect(screen.routes.placedOrders, hasLength(1));
    });

    testScreen('tells of an earlier order that went through after all, instead of placing a second one', (
      screen,
    ) async {
      await _showReview(screen);
      screen.api.on('POST', ordersRoute, (_) => FakeReply.unreachable());
      await _pay(screen);
      // The person leaves the form and starts again.
      await screen.show(const SizedBox());
      await screen.show(_filled);
      await _toReview(screen);
      screen.api.on('POST', ordersRoute, (request) {
        final placed = placedAnswer(request);
        return FakeReply(placed.status, placed.body, {'idempotency-replayed': 'true'});
      });
      await _pay(screen);
      expect(screen.api.sent('POST', ordersRoute).map((sent) => sent.headers['idempotency-key']).toSet(), hasLength(1));
      expect(find.textContaining('nothing was ordered now').hitTestable(), findsOneWidget);
      expect(screen.routes.placedOrders, isEmpty);
      await screen.tap(find.text('View order #$placedId'));
      expect(screen.routes.visited, const [AppDestination.order('$placedId')]);

      // Whoever wants one more gets it, after the review of it.
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _toReview(screen);
      await _pay(screen);
      expect(screen.api.sent('POST', ordersRoute).map((sent) => sent.headers['idempotency-key']).toSet(), hasLength(2));
      expect(screen.routes.placedOrders, hasLength(1));
    });

    for (final gaps in [
      [0],
      [250],
      [600],
      [250, 250, 250, 250, 250],
      [700, 700],
    ]) {
      testScreen('that went through after all is not followed by one more, with taps after ${gaps.join(', ')} ms', (
        screen,
      ) async {
        await _loseAnswer(screen);
        await screen.show(const SizedBox());
        await screen.show(_filled);
        await _toReview(screen);
        await screen.pass(PayGuard.quiet.inMilliseconds);
        // The shop knows the key of the lost order, and places another one under a new key.
        final lost = screen.api.sent('POST', ordersRoute).single.headers['idempotency-key'];
        screen.api.on('POST', ordersRoute, (request) {
          final placed = placedAnswer(request);
          return FakeReply(placed.status, placed.body, {
            if (request.headers['idempotency-key'] == lost) 'idempotency-replayed': 'true',
          });
        });
        final button = screen.tester.getCenter(find.text(r'Pay $0.47'));
        await screen.tester.tapAt(button);
        for (final gap in gaps) {
          await screen.pass(gap);
          await screen.tester.tapAt(button);
          await screen.tester.pump();
        }
        await screen.pass(1000);
        expect(screen.api.sent('POST', ordersRoute).map((sent) => sent.headers['idempotency-key']), [lost, lost]);
        expect(find.textContaining('nothing was ordered now').hitTestable(), findsOneWidget);
        expect(screen.routes.placedOrders, isEmpty);
      });
    }

    testScreen('says that it may have gone through for as long as nobody knows', (screen) async {
      final doubt = find.textContaining('We could not confirm your order, so it may have gone through.');
      await _loseAnswer(screen);
      expect(find.textContaining('Pay again to find out').hitTestable(), findsOneWidget);

      // Still offline: the price cannot be read, and nothing is sent.
      screen.api.on('GET', serviceRoute, (_) => FakeReply.unreachable());
      await _pay(screen);
      expect(screen.api.sent('POST', ordersRoute), hasLength(1));
      expect(doubt.hitTestable(), findsOneWidget);
      expect(find.textContaining('Could not reach the server.'), findsOneWidget);
      expect(find.text('View your orders'), findsOneWidget);

      screen.api.reply('GET', serviceRoute, serviceAnswer(price: '0.9900'));
      await screen.pass(PayGuard.quiet.inMilliseconds);
      await screen.tap(find.text('Reload price'));
      expect(doubt.hitTestable(), findsOneWidget);
      expect(find.text('View your orders'), findsOneWidget);

      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen, r'$0.99');
      expect(doubt, findsNothing);
      expect(screen.api.sent('POST', ordersRoute).map((sent) => sent.headers['idempotency-key']).toSet(), hasLength(1));
      expect(screen.routes.placedOrders, hasLength(1));
    });

    testScreen('that may have gone through keeps saying so beside a price that went up', (screen) async {
      await _loseAnswer(screen);
      screen.api.reply('GET', serviceRoute, serviceAnswer(price: '0.9900'));
      await _pay(screen);
      expect(screen.api.sent('POST', ordersRoute), hasLength(1));
      expect(
        find.textContaining(r'so it may have gone through. The price changed from $0.47 to $0.99.').hitTestable(),
        findsOneWidget,
      );
      await screen.tap(find.text('View your orders'));
      expect(screen.routes.visited, const [AppDestination.orders()]);
    });

    testScreen('keeps the form when the service is switched off just before the payment', (screen) async {
      await _showReview(screen);
      screen.api
        ..problem('POST', ordersRoute, 409, 'PRICE_CHANGED', extensions: {'listedPrice': '0.4700', 'currentPrice': '1'})
        ..problem('GET', serviceRoute, 404, 'NOT_FOUND');
      await _pay(screen);
      expect(find.textContaining('This service is temporarily unavailable.').hitTestable(), findsOneWidget);
      expect(find.text('Review and pay'), findsOneWidget);
      expect(find.text(imei), findsOneWidget);
    });

    testScreen('waits by itself while the first send still runs', (screen) async {
      await _showReview(screen);
      screen.api
        ..problem('POST', ordersRoute, 409, 'IDEMPOTENCY_IN_PROGRESS', headers: {'retry-after': '2'})
        ..on('POST', ordersRoute, placedAnswer);
      await _pay(screen);
      expect(find.textContaining('You do not need to place it again.').hitTestable(), findsOneWidget);
      expect(screen.routes.placedOrders, isEmpty);
      await screen.pass(2500);
      expect(screen.routes.placedOrders, hasLength(1));
    });
  });

  group('the same service over a form that was left open', () {
    /// The form is on its review, and "Order again" opened it once more with another IMEI.
    Future<void> showAgain(LiveScreen screen) async {
      await _showReview(screen);
      unawaited(
        screen.tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (_) => const OrderFormPage(serviceId: serviceId, imei: _other),
              ),
            ),
      );
      await screen.pass(1000);
    }

    testScreen('starts over with what the page was opened with', (screen) async {
      await showAgain(screen);
      expect(find.text('Service details'), findsOneWidget);
      expect(find.text('This IMEI is valid.').hitTestable(), findsOneWidget);
      await _toReview(screen);
      expect(find.text(_other), findsOneWidget);
      expect(find.text(imei), findsNothing);
    });

    testScreen('hands the placed order over once', (screen) async {
      await showAgain(screen);
      await _toReview(screen);
      screen.api.on('POST', ordersRoute, placedAnswer);
      await _pay(screen);
      expect(screen.api.sent('POST', ordersRoute).single.body, {
        'serviceId': serviceId,
        'inputs': {'imei': _other},
      });
      expect(screen.routes.placedOrders, hasLength(1));
    });
  });

  group('without a form', () {
    testScreen('the page leads to the services the account can order', (screen) async {
      await merchantWith(screen, read: (_) => problemReply(404, 'NOT_FOUND'));
      await screen.show(_filled);
      await screen.tap(find.text('Browse services'));
      expect(screen.routes.replaced, [const AppDestination.services()]);
    });

    testScreen('it tries again after a failure, and fills the boxes then', (screen) async {
      await merchantWith(screen, read: (_) => FakeReply.unreachable());
      await screen.show(_filled);
      expect(find.text('You are offline'), findsOneWidget);
      screen.api.reply('GET', serviceRoute, serviceAnswer());
      await screen.tap(find.text('Try again'));
      expect(find.text('This IMEI is valid.'), findsOneWidget);
    });

    testScreen('nothing of the account stays after a sign-out', (screen) async {
      await _showReview(screen);
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass();
      expect(find.text(imei), findsNothing);
      expect(find.text(r'$3,193.85'), findsNothing);
      await screen.tap(find.text('Sign in'));
      expect(screen.routes.visited, [const AppDestination.signIn()]);
    });
  });
}
