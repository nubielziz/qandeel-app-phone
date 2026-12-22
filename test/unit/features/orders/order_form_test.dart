import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';
import 'package:imei_hub/features/orders/domain/order_refusal.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'orders_fixtures.dart';

const _serviceRoute = '/client/services/{id}';
const _walletRoute = '/client/wallet';
const _orders = '/client/orders';

/// The answer of a placed order.
FakeReply _placed(SentRequest _) => FakeReply(201, {
  'orders': [orderRow(id: 901, status: 'pending')],
});

/// The stored answer of an order that an earlier send with the same key has placed.
FakeReply _replayed(SentRequest request) =>
    FakeReply(201, _placed(request).body, const {'idempotency-replayed': 'true'});

void main() {
  const second = Duration(seconds: 1);
  late FakeAsync time;
  late TestApp app;

  OrderFormState state() => app.container.read(orderFormProvider(42));
  OrderFormOpen open() => state() as OrderFormOpen;
  OrderFormController form() => app.container.read(orderFormProvider(42).notifier);
  List<SentRequest> sends() => app.api.sent('POST', _orders);
  List<String?> keys() => [for (final request in sends()) request.headers['idempotency-key']];
  int serviceReads() => app.api.sent('GET', _serviceRoute).length;
  void settle() => time.elapse(Duration.zero);

  /// Starts the app with a signed-in merchant. [stored] is what the device kept from before.
  void start({Map<String, String> stored = const {}}) {
    app = TestApp();
    app.secureStore.values.addAll(stored);
    app.signIn(AccountFamily.client).ignore();
    settle();
  }

  /// A test with a signed-in merchant whose wallet holds 15.0000, or cannot be read, under fake time.
  void formTest(String description, void Function() body, {bool walletFails = false}) => test(description, () {
    fakeAsync((async) {
      time = async;
      start();
      walletFails
          ? app.api.problem('GET', _walletRoute, 500, 'INTERNAL_ERROR')
          : app.api.reply('GET', _walletRoute, merchantWallet('15.0000'));
      body();
    });
  });

  void openForm([Map<String, Object?>? service]) {
    app.api.reply('GET', _serviceRoute, service ?? serviceAnswer());
    app.watch(orderFormProvider(42));
    settle();
  }

  /// Fills the IMEI and goes on to the review.
  void reachReview() {
    openForm();
    form().setField('imei', imei);
    expect(form().proceed(), isNull);
    expect(open().step, OrderStep.review);
  }

  void place() {
    form().place().ignore();
    settle();
  }

  group('opening', () {
    formTest('reads the service with its own price and what the wallet can spend', () {
      app.api.reply('GET', _serviceRoute, serviceAnswer());
      app.watch(orderFormProvider(42));
      expect(state(), isA<OrderFormLoading>());
      settle();
      expect(app.api.sent('GET', _serviceRoute).single.path, '/client/services/42');
      expect(open().step, OrderStep.details);
      expect(open().draft.total, Money.parse('3.2', 'USD'));
      expect(open().available, Money.parse('15', 'USD'));
      expect(open().afterOrder, Money.parse('11.8', 'USD'));
      expect(open().isLowBalance, isFalse);
    });

    formTest('still lets a merchant order while the wallet cannot be read', walletFails: true, () {
      reachReview();
      expect(open().available, isNull);
      expect(open().afterOrder, isNull);
      expect(open().isLowBalance, isFalse);
      app.api.on('POST', _orders, _placed);
      place();
      expect(open().placedOrderId, 901);
    });

    formTest('says a service the account may not order is not available', () {
      app.api.problem('GET', _serviceRoute, 404, ApiCodes.notFound);
      app.watch(orderFormProvider(42));
      settle();
      expect(state(), isA<OrderFormUnavailable>());
    });

    formTest('keeps another failure until the service can be read', () {
      app.api.problem('GET', _serviceRoute, 500, 'INTERNAL_ERROR');
      app.watch(orderFormProvider(42));
      settle();
      expect(state(), isA<OrderFormFailed>());
      app.api.reply('GET', _serviceRoute, serviceAnswer());
      form().reload().ignore();
      expect(state(), isA<OrderFormLoading>());
      settle();
      expect(state(), isA<OrderFormOpen>());
    });
  });

  group('the details', () {
    formTest('show their messages only after the first try, and name the first box', () {
      openForm();
      expect(open().messages, isEmpty);
      expect(form().proceed(), inputBox('imei'));
      expect(open().step, OrderStep.details);
      expect(open().messages[inputBox('imei')], 'This field is required.');
      form().setField('imei', '123');
      expect(open().messages[inputBox('imei')], 'An IMEI has 15 digits.');
      form().setField('imei', imei);
      expect(open().messages, isEmpty);
      expect(form().proceed(), isNull);
      expect(open().step, OrderStep.review);
    });

    formTest('keep what was entered from one step to the other', () {
      reachReview();
      form().editDetails();
      expect(open().step, OrderStep.details);
      expect(open().draft.values, {'imei': imei});
      form().setField('imei', '');
      expect(form().proceed(), inputBox('imei'));
      expect(open().step, OrderStep.details);
    });

    formTest('of a service that asks for nothing go straight on', () {
      openForm(serviceAnswer(fields: []));
      expect(open().draft.needsDetails, isFalse);
      expect(form().proceed(), isNull);
      app.api.on('POST', _orders, _placed);
      place();
      expect(sends().single.body, {'serviceId': 42});
    });

    formTest('check a quantity of a range, total it and warn of a wallet that does not cover it', () {
      openForm(serviceAnswer(min: 2, max: 50, fields: []));
      form().setQuantity('99');
      expect(form().proceed(), quantityBox);
      expect(open().messages[quantityBox], 'Enter a quantity from 2 to 50.');
      form().setQuantity('7');
      expect(form().proceed(), isNull);
      expect(open().draft.total, Money.parse('22.4', 'USD'));
      expect(open().isLowBalance, isTrue);
      app.api.on('POST', _orders, _placed);
      place();
      expect(sends().single.body, {'serviceId': 42, 'quantity': 7});
    });

    formTest('send the chosen pack', () {
      openForm(serviceAnswer(packs: [5, 10], fields: []));
      form().setQuantity('10');
      form().proceed();
      app.api.on('POST', _orders, _placed);
      place();
      expect(sends().single.body, {'serviceId': 42, 'quantity': 10});
    });

    formTest('ask a file service without fields for its file', () {
      openForm(serviceAnswer(type: 'file', fields: []));
      expect(form().proceed(), fileBox);
      expect(open().messages[fileBox], 'Attach the file this service needs.');
      form().setFile(9);
      expect(form().proceed(), isNull);
      app.api.on('POST', _orders, _placed);
      place();
      expect(sends().single.body, {'serviceId': 42, 'fileId': 9});
    });
  });

  group('placing the order', () {
    formTest('sends the values with a key and reads the wallet and the lists again', () {
      app.api
        ..example('GET', _orders)
        ..example('GET', '/client/dashboard');
      app
        ..watch(merchantOrdersProvider)
        ..watch(orderDashboardProvider);
      reachReview();
      app.api.on('POST', _orders, _placed);
      place();
      time.elapse(second);
      expect(sends().single.body, {
        'serviceId': 42,
        'inputs': {'imei': imei},
      });
      expect(keys().single, isNotEmpty);
      expect(open().placedOrderId, 901);
      expect(open().isSending, isFalse);
      expect(app.api.sent('GET', _walletRoute), hasLength(2));
      expect(app.api.sent('GET', _orders), hasLength(2));
      expect(app.api.sent('GET', '/client/dashboard'), hasLength(2));

      place();
      form().setField('imei', otherImei);
      expect(sends(), hasLength(1));
      expect(open().draft.values['imei'], imei);
    });

    formTest('sends once for two taps, and nothing changes while it is on its way', () {
      reachReview();
      app.api.on('POST', _orders, (_) => Completer<FakeReply>().future);
      place();
      place();
      form().setField('imei', otherImei);
      form().editDetails();
      expect(sends(), hasLength(1));
      expect(open().isSending, isTrue);
      expect(open().step, OrderStep.review);
      expect(open().draft.values['imei'], imei);
    });

    formTest('keeps the key after a lost connection, also for other entries, and says that it may have worked', () {
      reachReview();
      app.api.on('POST', _orders, (_) => FakeReply.unreachable());
      place();
      expect(open().refusal, isA<OrderUnsure>().having((r) => r.failure, 'failure', isA<NetworkFailure>()));
      expect(open().step, OrderStep.review);
      place();
      form().editDetails();
      form().setField('imei', otherImei);
      form().proceed();
      place();
      expect(keys(), hasLength(3));
      expect(keys().toSet(), hasLength(1));
      expect(serviceReads(), 4);
    });

    formTest('says that the order before went through when the API knows its key from other entries', () {
      reachReview();
      app.api.on('POST', _orders, (_) => FakeReply.unreachable());
      place();
      form().editDetails();
      form().setField('imei', otherImei);
      form().proceed();
      app.api.problem('POST', _orders, 409, ApiCodes.idempotencyKeyReused);
      place();
      expect(open().refusal, isA<EarlierOrderPlaced>().having((r) => r.orderId, 'orderId', isNull));
      expect(open().placedOrderId, isNull);
      app.api.on('POST', _orders, _placed);
      place();
      expect(open().placedOrderId, 901);
      final [first, refused, placed] = keys();
      expect(refused, first);
      expect(placed, isNot(first));
    });

    formTest('takes an answer without an order as a failed send and keeps the key', () {
      reachReview();
      app.api.reply('POST', _orders, {'orders': <Object>[]});
      place();
      expect(open().placedOrderId, isNull);
      expect((open().refusal! as OrderUnsure).failure, isA<InvalidResponseFailure>());
      place();
      expect(keys().toSet(), hasLength(1));
    });

    formTest('waits for the first send to finish and sends the same order again', () {
      reachReview();
      app.api
        ..problem('POST', _orders, 409, ApiCodes.idempotencyInProgress, headers: {'retry-after': '4'})
        ..on('POST', _orders, _placed);
      place();
      expect(open().isWaiting, isTrue);
      expect(open().isSending, isTrue);
      time.elapse(second * 3);
      expect(sends(), hasLength(1));
      time.elapse(second);
      expect(open().placedOrderId, 901);
      expect(open().isWaiting, isFalse);
      expect(keys().toSet(), hasLength(1));
    });

    formTest('gives up after three waits, and keeps the key for the next tap', () {
      reachReview();
      app.api.problem('POST', _orders, 409, ApiCodes.idempotencyInProgress);
      place();
      time.elapse(second * 10);
      expect(sends(), hasLength(4));
      expect(open().isSending, isFalse);
      expect(open().isWaiting, isFalse);
      expect((open().refusal! as OrderFailed).failure.code, ApiCodes.idempotencyInProgress);
      app.api.on('POST', _orders, _placed);
      place();
      expect(keys().toSet(), hasLength(1));
    });

    formTest('stops waiting when the form is closed', () {
      app.api.reply('GET', _serviceRoute, serviceAnswer(fields: []));
      final page = app.container.listen(orderFormProvider(42), (_, _) {});
      settle();
      form().proceed();
      app.api.problem('POST', _orders, 409, ApiCodes.idempotencyInProgress);
      place();
      page.close();
      time.elapse(second * 10);
      expect(sends(), hasLength(1));
    });

    for (final (during, code) in [('a send', null), ('a wait', ApiCodes.idempotencyInProgress)]) {
      formTest('leaves nothing of the order after a sign-out during $during', () {
        reachReview();
        final answer = Completer<FakeReply>();
        app.api
          ..on('POST', _orders, (_) => code == null ? answer.future : problemReply(409, code))
          ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
        place();
        app.container.read(sessionControllerProvider.notifier).signOut().ignore();
        settle();
        if (code == null) answer.complete(problemReply(409, ApiCodes.insufficientFunds));
        time.elapse(second * 10);
        expect(state(), isA<OrderFormUnavailable>());
        expect(sends(), hasLength(1));
      });
    }

    formTest('keeps the key of this account when a send of the previous account succeeds late', () {
      reachReview();
      final previous = Completer<FakeReply>();
      final current = Completer<FakeReply>();
      app.api
        ..on('POST', _orders, (_) => previous.future)
        ..on('POST', _orders, (_) => current.future)
        ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
      place();
      app.container.read(sessionControllerProvider.notifier).signOut().ignore();
      settle();
      app.signIn(AccountFamily.client, account: {'id': 78}).ignore();
      settle();
      form().setField('imei', imei);
      form().proceed();
      place();
      previous.complete(_placed(sends().first));
      settle();
      current.complete(FakeReply.unreachable());
      settle();
      place();
      final [before, lost, again] = keys();
      expect(lost, isNot(before));
      expect(again, lost);
    });

    formTest('says nothing when the session ended', () {
      reachReview();
      app.api.problem('POST', _orders, 401, ApiCodes.unauthorized);
      place();
      expect(state(), isA<OrderFormUnavailable>());
    });
  });

  group('a refused order', () {
    for (final (code, kind) in [
      (ApiCodes.insufficientFunds, isA<InsufficientFunds>()),
      (ApiCodes.serviceDisabled, isA<OrderFailed>()),
      (ApiCodes.duplicateOrder, isA<DuplicateOrder>().having((r) => r.orderId, 'orderId', 5)),
      (ApiCodes.walletFrozen, isA<OrderFailed>()),
    ]) {
      formTest('$code stays on the review', () {
        reachReview();
        app.api.problem('POST', _orders, 409, code, extensions: {'orderId': 5});
        place();
        expect(open().refusal, kind);
        expect(open().refusal?.failure.code, code);
        expect(open().step, OrderStep.review);
        expect(open().isSending, isFalse);
        expect(serviceReads(), 2);
      });
    }

    formTest('at a moved price shows both and reads the service again before the next send', () {
      reachReview();
      app.api
        ..reply('GET', _serviceRoute, serviceAnswer())
        ..reply('GET', _serviceRoute, serviceAnswer(price: '3.5000'))
        ..problem(
          'POST',
          _orders,
          409,
          ApiCodes.priceChanged,
          extensions: {'listedPrice': '3.2000', 'currentPrice': '3.5000'},
        );
      place();
      expect(open().refusal, isA<PriceChanged>().having((r) => r.current.amount, 'current', '3.5000'));
      expect(open().step, OrderStep.review);
      expect(serviceReads(), 3);
      expect(open().draft.total, Money.parse('3.5', 'USD'));
      expect(open().draft.values, {'imei': imei});
      app.api.on('POST', _orders, _placed);
      place();
      expect(open().placedOrderId, 901);
      expect(serviceReads(), 4);
    });

    formTest('at a moved price sends nothing while the new price could not be read', () {
      reachReview();
      app.api
        ..reply('GET', _serviceRoute, serviceAnswer())
        ..problem('GET', _serviceRoute, 500, 'INTERNAL_ERROR')
        ..problem('POST', _orders, 409, ApiCodes.priceChanged);
      place();
      place();
      expect(sends(), hasLength(1));
      expect(serviceReads(), 4);
      expect(open().isReloading, isFalse);
      expect(open().reloadFailure?.code, 'INTERNAL_ERROR');
      app.api.reply('GET', _serviceRoute, serviceAnswer(price: '3.5000'));
      place();
      expect(sends(), hasLength(1));
      expect(open().reloadFailure, isNull);
      app.api.on('POST', _orders, _placed);
      place();
      expect(open().placedOrderId, 901);
    });

    formTest('at a moved price shows that the service is being read, and a tap then reads it itself, once', () {
      reachReview();
      final dropped = Completer<FakeReply>();
      final answer = Completer<FakeReply>();
      app.api
        ..reply('GET', _serviceRoute, serviceAnswer())
        ..on('GET', _serviceRoute, (_) => dropped.future)
        ..on('GET', _serviceRoute, (_) => answer.future)
        ..problem('POST', _orders, 409, ApiCodes.priceChanged);
      place();
      expect(open().isReloading, isTrue);
      place();
      place();
      expect(serviceReads(), 4);
      expect(open().isSending, isTrue);
      expect(sends(), hasLength(1));
      answer.complete(FakeReply(200, serviceAnswer(price: '3.5000')));
      settle();
      expect(open().isSending, isFalse);
      expect(open().isReloading, isFalse);
      expect(open().draft.total, Money.parse('3.5', 'USD'));
      expect(sends(), hasLength(1));
    });

    for (final (newer, price) in [('answered', '3.5000'), ('failed', null)]) {
      formTest('ignores an older read that answers after the newer one $newer', () {
        reachReview();
        final older = Completer<FakeReply>();
        app.api.on('GET', _serviceRoute, (_) => older.future);
        price == null
            ? app.api.problem('GET', _serviceRoute, 500, 'INTERNAL_ERROR')
            : app.api.reply('GET', _serviceRoute, serviceAnswer(price: price));
        form().reload().ignore();
        settle();
        form().reload().ignore();
        settle();
        older.complete(FakeReply(200, serviceAnswer()));
        settle();
        expect(open().draft.total, Money.parse(price ?? '3.2', 'USD'));
        expect(open().isReloading, isFalse);
        if (price == null) {
          // The newer read did not arrive: the next tap only reads.
          app.api.reply('GET', _serviceRoute, serviceAnswer(price: '3.5000'));
          place();
          expect(sends(), isEmpty);
          expect(open().draft.total, Money.parse('3.5', 'USD'));
        }
      });
    }

    formTest('on a box goes back to the details and says why there, until the box is typed in', () {
      openForm(serviceAnswer(fields: [imeiField, field('note')]));
      form()
        ..setField('imei', imei)
        ..setField('note', 'hello');
      form().proceed();
      app.api.problem(
        'POST',
        _orders,
        422,
        ApiCodes.validationFailed,
        errors: [(field: 'inputs.imei', code: 'invalid_imei'), (field: 'inputs.note', code: 'pattern')],
      );
      place();
      expect(open().step, OrderStep.details);
      expect(open().refusal, isA<BoxesRefused>());
      expect(open().messages.keys, [inputBox('imei'), inputBox('note')]);
      form().setField('imei', otherImei);
      expect(open().messages.keys, [inputBox('note')]);
      expect(form().proceed(), isNull);
      expect(open().messages, isEmpty);
      expect(open().refusal, isNull);
      expect(serviceReads(), 2);
    });

    formTest('for its quantity reads the service again and words the message by the new rule', () {
      openForm(serviceAnswer(min: 2, max: 50, fields: []));
      form().setQuantity('40');
      form().proceed();
      app.api
        ..reply('GET', _serviceRoute, serviceAnswer(min: 2, max: 50, fields: []))
        ..reply('GET', _serviceRoute, serviceAnswer(min: 2, max: 20, fields: []))
        ..problem(
          'POST',
          _orders,
          422,
          ApiCodes.validationFailed,
          errors: [(field: 'quantity', code: 'invalid_quantity')],
        );
      place();
      expect(serviceReads(), 3);
      expect(open().step, OrderStep.details);
      expect(open().draft.quantityText, '2');
      expect(open().messages[quantityBox], 'Enter a quantity from 2 to 20.');
    });

    formTest('for no box of the form stays on the review with its sentence', () {
      reachReview();
      app.api.problem(
        'POST',
        _orders,
        422,
        ApiCodes.validationFailed,
        errors: [(field: 'serviceId', code: 'required')],
      );
      place();
      expect(open().step, OrderStep.review);
      expect(open().messages, isEmpty);
      expect((open().refusal! as OrderFailed).message, 'This field is required.');
    });
  });

  group('the read before the send', () {
    /// What the next read of the service answers, and a POST that would be accepted.
    void serviceNow(Map<String, Object?> answer) => app.api
      ..reply('GET', _serviceRoute, answer)
      ..on('POST', _orders, _placed);

    formTest('sends nothing at a higher price than the one on screen, and the next tap sends at it', () {
      reachReview();
      serviceNow(serviceAnswer(price: '3.5000'));
      place();
      expect(sends(), isEmpty);
      final refusal = open().refusal! as PriceChanged;
      expect(refusal.listed, Money.parse('3.2', 'USD'));
      expect(refusal.current, Money.parse('3.5', 'USD'));
      expect(refusal.failure, isA<ApiFailure>().having((f) => (f.status, f.code), 'refusal', (409, 'PRICE_CHANGED')));
      expect(open().isSending, isFalse);
      expect(open().step, OrderStep.review);
      expect(open().draft.total, Money.parse('3.5', 'USD'));
      place();
      expect(sends(), hasLength(1));
      expect(open().placedOrderId, 901);
    });

    for (final price in ['3.2000', '3.0000']) {
      formTest('sends at once at $price', () {
        reachReview();
        serviceNow(serviceAnswer(price: price));
        place();
        expect(serviceReads(), 2);
        expect(sends(), hasLength(1));
        expect(open().placedOrderId, 901);
      });
    }

    formTest('sends nothing at a higher price than the one that was agreed to, however long the agreement took', () {
      reachReview();
      final agreed = open().draft;
      // The price moves while the phone asks for the fingerprint.
      app.api.reply('GET', _serviceRoute, serviceAnswer(price: '3.5000'));
      form().reload().ignore();
      settle();
      expect(open().draft.total, Money.parse('3.5', 'USD'));
      form().place(shown: agreed).ignore();
      settle();
      expect(sends(), isEmpty);
      final changed = open().refusal! as PriceChanged;
      expect((changed.listed, changed.current), (Money.parse('3.2', 'USD'), Money.parse('3.5', 'USD')));
      app.api.on('POST', _orders, _placed);
      place();
      expect(open().placedOrderId, 901);
    });

    formTest('that fails sends nothing and says why', () {
      reachReview();
      app.api
        ..problem('GET', _serviceRoute, 500, 'INTERNAL_ERROR')
        ..on('POST', _orders, _placed);
      place();
      expect(sends(), isEmpty);
      expect(open().isSending, isFalse);
      expect(open().reloadFailure?.code, 'INTERNAL_ERROR');
      app.api.reply('GET', _serviceRoute, serviceAnswer());
      place();
      expect(open().reloadFailure, isNull);
      expect(open().placedOrderId, 901);
    });

    formTest('of a service that was switched off sends nothing, and what was entered waits for it', () {
      reachReview();
      app.api.problem('GET', _serviceRoute, 404, ApiCodes.notFound);
      place();
      expect(sends(), isEmpty);
      expect(open().isSending, isFalse);
      expect(open().reloadFailure, isA<ApiFailure>().having((f) => f.status, 'status', 404));
      expect(open().draft.values, {'imei': imei});
      serviceNow(serviceAnswer());
      place();
      expect(open().placedOrderId, 901);
    });

    formTest('shows the details when the quantity had to change', () {
      openForm(serviceAnswer(min: 1, max: 50, fields: []));
      form().setQuantity('30');
      form().proceed();
      serviceNow(serviceAnswer(min: 5, max: 10, fields: []));
      place();
      expect(sends(), isEmpty);
      expect(open().isSending, isFalse);
      expect(open().step, OrderStep.details);
      expect(open().draft.quantityText, '5');
      expect(open().messages[quantityBox], 'Enter a quantity from 5 to 10.');
    });

    for (final (change, before, typed, after, message) in [
      (
        'one per order to exactly 5',
        serviceAnswer(fields: []),
        null,
        serviceAnswer(min: 5, max: 5, fields: []),
        'This service sells 5 per order.',
      ),
      (
        'exactly 5 to exactly 10',
        serviceAnswer(min: 5, max: 5, fields: []),
        null,
        serviceAnswer(min: 10, max: 10, fields: []),
        'This service sells 10 per order.',
      ),
      (
        'a range to exactly 25',
        serviceAnswer(min: 1, max: 50, fields: []),
        '3',
        serviceAnswer(min: 25, max: 25, fields: []),
        'This service sells 25 per order.',
      ),
      (
        'a range to one per order',
        serviceAnswer(min: 1, max: 50, fields: []),
        '3',
        serviceAnswer(fields: []),
        'This service sells 1 per order.',
      ),
      (
        'packs to one pack',
        serviceAnswer(packs: [5, 10], fields: []),
        null,
        serviceAnswer(packs: [100], fields: []),
        'This service sells 100 per order.',
      ),
    ]) {
      formTest('sends nothing when the quantity went from $change', () {
        openForm(before);
        if (typed != null) form().setQuantity(typed);
        expect(form().proceed(), isNull);
        serviceNow(after);
        place();
        expect(sends(), isEmpty);
        expect(open().isSending, isFalse);
        expect(open().step, OrderStep.details);
        expect(open().messages[quantityBox], message);
      });
    }

    formTest('shows the details with the message when its checks find a problem', () {
      reachReview();
      serviceNow(serviceAnswer(fields: [imeiField, field('note')]));
      place();
      expect(sends(), isEmpty);
      expect(open().isSending, isFalse);
      expect(open().step, OrderStep.details);
      expect(open().messages[inputBox('note')], 'This field is required.');
    });

    formTest('names a box that is gone before anything is paid, and leaves it out with the next tap', () {
      openForm(serviceAnswer(fields: [imeiField, field('note', required: false), field('colour', required: false)]));
      form()
        ..setField('imei', imei)
        ..setField('note', 'Blue');
      expect(form().proceed(), isNull);
      // Nothing was typed for the colour, so nobody misses it.
      serviceNow(serviceAnswer());
      place();
      expect(sends(), isEmpty);
      expect(open().isSending, isFalse);
      expect(open().step, OrderStep.review);
      final label = field('note')['label'];
      expect(
        (open().refusal! as OrderFailed).message,
        'This service no longer asks for: $label. Check the order, then pay again.',
      );
      place();
      expect((sends().single.body! as Map)['inputs'], {'imei': imei});
      expect(open().placedOrderId, 901);
    });

    formTest('runs once for two taps, holds the form and drops a read that was running', () {
      reachReview();
      final dropped = Completer<FakeReply>();
      final answer = Completer<FakeReply>();
      app.api
        ..on('GET', _serviceRoute, (_) => dropped.future)
        ..on('GET', _serviceRoute, (_) => answer.future)
        ..on('POST', _orders, _placed);
      form().reload().ignore();
      settle();
      place();
      place();
      form().setField('imei', otherImei);
      form().editDetails();
      form().reload().ignore();
      settle();
      expect(serviceReads(), 3);
      expect(open().isSending, isTrue);
      expect(open().isReloading, isFalse);
      expect(open().step, OrderStep.review);
      expect(open().draft.values, {'imei': imei});
      answer.complete(FakeReply(200, serviceAnswer()));
      settle();
      dropped.complete(FakeReply(200, serviceAnswer(price: '9.0000')));
      settle();
      expect(sends(), hasLength(1));
      expect(open().placedOrderId, 901);
      expect(open().draft.total, Money.parse('3.2', 'USD'));
    });

    formTest('that a sign-out interrupts sends nothing', () {
      reachReview();
      final answer = Completer<FakeReply>();
      app.api
        ..on('GET', _serviceRoute, (_) => answer.future)
        ..on('POST', _orders, _placed);
      place();
      app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
      answer.complete(FakeReply(200, serviceAnswer()));
      settle();
      expect(state(), isA<OrderFormUnavailable>());
      expect(sends(), isEmpty);
    });
  });

  group('a price event', () {
    void priceEvent() {
      app.container.read(liveBusProvider).add(const LiveNotice(category: 'price'));
      time.elapse(second);
    }

    formTest('reads the service again while the form can be edited, and keeps what was typed', () {
      openForm(serviceAnswer(min: 1, max: 50));
      form()
        ..setQuantity('3')
        ..setField('imei', imei);
      app.api.reply('GET', _serviceRoute, serviceAnswer(price: '3.5000', min: 1, max: 50));
      priceEvent();
      expect(serviceReads(), 2);
      expect(open().draft.total, Money.parse('10.5', 'USD'));
      expect(open().draft.quantityText, '3');
      expect(open().draft.values, {'imei': imei});
      expect(open().step, OrderStep.details);
    });

    formTest('that changes a fixed quantity takes the review back to the details and says why', () {
      openForm(serviceAnswer(min: 1, max: 50, fields: []));
      form().setQuantity('3');
      form().proceed();
      app.api.reply('GET', _serviceRoute, serviceAnswer(min: 25, max: 25, fields: []));
      priceEvent();
      expect(open().step, OrderStep.details);
      expect(open().messages[quantityBox], 'This service sells 25 per order.');
    });

    formTest('reads nothing while the order is sent, nor after it was placed', () {
      reachReview();
      final answer = Completer<FakeReply>();
      app.api.on('POST', _orders, (_) => answer.future);
      place();
      priceEvent();
      expect(serviceReads(), 2);
      answer.complete(_placed(sends().first));
      settle();
      time.elapse(second * 5);
      priceEvent();
      expect(serviceReads(), 2);
    });
  });

  group('a send whose outcome is unknown', () {
    /// The merchant's list and wallet on screen behind the form on its review.
    void behind() {
      app.api.example('GET', _orders);
      app
        ..watch(merchantOrdersProvider)
        ..watch(walletProvider);
    }

    List<int> readsBehind() => [app.api.sent('GET', _orders).length, app.api.sent('GET', _walletRoute).length];

    formTest('reads the lists and the wallet again', () {
      behind();
      reachReview();
      app.api.on('POST', _orders, (_) => FakeReply.unreachable());
      place();
      time.elapse(second);
      expect(readsBehind(), [2, 2]);
    });

    formTest('reads them again also when the form was closed', () {
      behind();
      app.api.reply('GET', _serviceRoute, serviceAnswer(fields: []));
      final page = app.container.listen(orderFormProvider(42), (_, _) {});
      settle();
      form().proceed();
      final answer = Completer<FakeReply>();
      app.api.on('POST', _orders, (_) => answer.future);
      place();
      page.close();
      settle();
      answer.complete(FakeReply.unreachable());
      time.elapse(second);
      expect(readsBehind(), [2, 2]);
    });

    formTest('reads them again when the form was closed while it waited for the first send', () {
      behind();
      app.api.reply('GET', _serviceRoute, serviceAnswer(fields: []));
      final page = app.container.listen(orderFormProvider(42), (_, _) {});
      settle();
      form().proceed();
      app.api.problem('POST', _orders, 409, ApiCodes.idempotencyInProgress);
      place();
      page.close();
      time.elapse(second * 10);
      expect(sends(), hasLength(1));
      expect(readsBehind(), [2, 2]);
    });

    formTest('leaves open what stays in the wallet, which may have paid already', () {
      reachReview();
      expect(open().afterOrder, isNotNull);
      app.api
        ..on('POST', _orders, (_) => FakeReply.unreachable())
        ..reply('GET', _walletRoute, merchantWallet('1.0000'));
      place();
      time.elapse(second);
      expect(open().refusal, isA<OrderUnsure>());
      expect(open().available, Money.parse('1', 'USD'));
      expect((open().afterOrder, open().isLowBalance), (null, false));
    });

    formTest('stays unknown until the API has looked for the order, whatever else is said meanwhile', () {
      reachReview();
      app.api.on('POST', _orders, (_) => FakeReply.unreachable());
      place();
      expect(open().doubt, isA<NetworkFailure>());

      app.api.problem('GET', _serviceRoute, 500, 'INTERNAL_ERROR');
      place();
      expect(open().reloadFailure, isNotNull);
      expect(open().doubt, isNotNull);

      app.api.reply('GET', _serviceRoute, serviceAnswer(price: '3.5000'));
      place();
      expect(open().refusal, isA<PriceChanged>());
      expect(open().doubt, isNotNull);

      for (final (status, code) in [(429, ApiCodes.rateLimited), (403, ApiCodes.csrfFailed)]) {
        app.api.problem('POST', _orders, status, code);
        place();
        expect((open().refusal! as OrderFailed).failure.code, code);
        expect(open().doubt, isNotNull, reason: code);
        expect(open().afterOrder, isNull, reason: code);
      }

      app.api.problem('POST', _orders, 409, ApiCodes.insufficientFunds);
      place();
      expect(open().doubt, isNull);
      expect(open().afterOrder, isNotNull);
      expect(keys().toSet(), hasLength(1));
    });

    formTest('is over with the answer of the next send', () {
      reachReview();
      app.api
        ..on('POST', _orders, (_) => FakeReply.unreachable())
        ..on('POST', _orders, _placed);
      place();
      place();
      expect(open().placedOrderId, 901);
      expect(open().doubt, isNull);
    });

    formTest('is not an ordinary refusal, which reads nothing', () {
      behind();
      reachReview();
      app.api.problem(
        'POST',
        _orders,
        422,
        ApiCodes.validationFailed,
        errors: [(field: 'serviceId', code: 'required')],
      );
      place();
      time.elapse(second);
      expect(readsBehind(), [1, 1]);
    });
  });

  group('a send again after a lost answer', () {
    final note = field('note', required: false);

    /// The first answer is lost, the service changes, and the same form is sent once more.
    void lose(Map<String, Object?> before, Map<String, Object?> after) {
      openForm(before);
      form().setField('imei', imei);
      form().proceed();
      app.api.on('POST', _orders, (_) => FakeReply.unreachable());
      place();
      app.api.reply('GET', _serviceRoute, after);
    }

    for (final (change, before, after) in [
      ('allows more than one per order', serviceAnswer(), serviceAnswer(max: 10)),
      ('dropped an optional field', serviceAnswer(fields: [imeiField, note]), serviceAnswer()),
      ('moved its fields', serviceAnswer(fields: [imeiField, note]), serviceAnswer(fields: [note, imeiField])),
    ]) {
      formTest('is the same body and key when the service $change', () {
        openForm(before);
        form()
          ..setField('imei', imei)
          ..setField('note', 'hello');
        form().proceed();
        app.api.on('POST', _orders, (_) => FakeReply.unreachable());
        place();
        app.api.reply('GET', _serviceRoute, after);
        place();
        final [first, again] = sends();
        expect(again.body, first.body);
        expect(keys().toSet(), hasLength(1));
      });
    }

    formTest('stays so through an answer that says to slow down', () {
      lose(serviceAnswer(), serviceAnswer(max: 10));
      app.api.problem('POST', _orders, 429, ApiCodes.rateLimited);
      place();
      place();
      expect(keys(), hasLength(3));
      expect(keys().toSet(), hasLength(1));
    });

    formTest('stays so while the API still works on the first one', () {
      lose(serviceAnswer(), serviceAnswer(max: 10));
      app.api.problem('POST', _orders, 409, ApiCodes.idempotencyInProgress);
      place();
      time.elapse(second * 10);
      expect(open().isSending, isFalse);
      app.api.on('POST', _orders, _placed);
      place();
      expect(open().placedOrderId, 901);
      expect(sends().last.body, sends().first.body);
      expect(keys().toSet(), hasLength(1));
    });

    formTest('is what the form holds once the API refuses the order', () {
      lose(serviceAnswer(), serviceAnswer(max: 10));
      app.api.problem('POST', _orders, 409, ApiCodes.insufficientFunds);
      place();
      app.api.on('POST', _orders, _placed);
      place();
      expect(sends().last.body, containsPair('quantity', 1));
    });

    formTest('is something else once something else was entered, with the same key', () {
      lose(serviceAnswer(), serviceAnswer());
      form().setField('imei', otherImei);
      app.api.on('POST', _orders, _placed);
      place();
      expect(sends().last.body, {
        'serviceId': 42,
        'inputs': {'imei': otherImei},
      });
      expect(keys().toSet(), hasLength(1));
      expect(open().placedOrderId, 901);
    });
  });

  group('the next form after an order without an answer', () {
    /// Another opening of the same page. The answer to its order is [answer].
    void orderAgain(ReplyWith answer) {
      openForm();
      form().setField('imei', imei);
      form().proceed();
      app.api.on('POST', _orders, answer);
      place();
    }

    /// Orders from a page that is left before the answer, and gives the function that ends its request.
    void Function(FakeReply answer) leaveBehind() {
      app.api.reply('GET', _serviceRoute, serviceAnswer());
      final page = app.container.listen(orderFormProvider(42), (_, _) {});
      settle();
      form().setField('imei', imei);
      form().proceed();
      final answer = Completer<FakeReply>();
      app.api.on('POST', _orders, (_) => answer.future);
      place();
      page.close();
      settle();
      return (reply) {
        answer.complete(reply);
        settle();
      };
    }

    formTest('says that the first went through, leads to it, and orders once more only when asked', () {
      leaveBehind()(FakeReply.unreachable());
      orderAgain(_replayed);
      expect(open().refusal, isA<EarlierOrderPlaced>().having((r) => r.orderId, 'orderId', 901));
      expect(open().placedOrderId, isNull);
      expect(open().isSending, isFalse);
      // Away from the Pay button, which would now order one more.
      expect(open().step, OrderStep.details);
      app.api.on('POST', _orders, _placed);
      form().proceed();
      place();
      expect(open().placedOrderId, 901);
      final [first, replay, second] = keys();
      expect(replay, first);
      expect(second, isNot(first));
    });

    formTest('simply orders when the first never arrived', () {
      leaveBehind()(FakeReply.unreachable());
      orderAgain(_placed);
      expect(open().placedOrderId, 901);
      expect(open().refusal, isNull);
      expect(keys().toSet(), hasLength(1));
    });

    formTest('says so also after the app was started again', () {
      leaveBehind()(FakeReply.unreachable());
      final first = keys().single;
      start(stored: app.secureStore.values);
      app.api.reply('GET', _walletRoute, merchantWallet('15.0000'));
      orderAgain(_replayed);
      expect(keys().single, first);
      expect(open().refusal, isA<EarlierOrderPlaced>());
    });

    formTest('takes a key of its own once the first has its answer, also when nobody was there for it', () {
      leaveBehind()(_placed(sends().last));
      orderAgain(_placed);
      expect(open().placedOrderId, 901);
      expect(keys().toSet(), hasLength(2));
    });

    formTest('asks for the first while its request still runs, and its answer comes too late to change that', () {
      final end = leaveBehind();
      orderAgain((_) => problemReply(409, ApiCodes.idempotencyInProgress));
      app.api.on('POST', _orders, _replayed);
      end(_placed(sends().first));
      time.elapse(second);
      expect(keys().toSet(), hasLength(1));
      expect(open().refusal, isA<EarlierOrderPlaced>().having((r) => r.orderId, 'orderId', 901));
    });

    formTest('asks for the first also while the device keeps its secure storage closed', () {
      app.secureStore.isLocked = true;
      leaveBehind()(FakeReply.unreachable());
      orderAgain(_replayed);
      expect(open().refusal, isA<EarlierOrderPlaced>());
      expect(keys().toSet(), hasLength(1));
    });
  });

  formTest('a service read again with another rule opens the details at the new default', () {
    openForm(serviceAnswer(min: 1, max: 50, fields: []));
    form().setQuantity('30');
    form().proceed();
    app.api.reply('GET', _serviceRoute, serviceAnswer(min: 1, max: 50, fields: []));
    form().reload().ignore();
    settle();
    expect(open().step, OrderStep.review);
    app.api.reply('GET', _serviceRoute, serviceAnswer(min: 5, max: 10, fields: []));
    form().reload().ignore();
    settle();
    expect(open().step, OrderStep.details);
    expect(open().draft.quantityText, '5');
  });
}
