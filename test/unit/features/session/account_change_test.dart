import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/data/merchant_service_dto.dart';
import 'package:imei_hub/features/catalog/domain/catalog_repository.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/data/invoice_dto.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/preferences_controllers.dart';
import 'package:imei_hub/features/notifications/data/preferences_dto.dart';
import 'package:imei_hub/features/notifications/domain/notification_preferences.dart';
import 'package:imei_hub/features/notifications/domain/notifications_repository.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/data/top_up_dto.dart';
import 'package:imei_hub/features/wallet/data/wallet_dto.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/domain/top_up_repository.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import '../../../support/contract.dart';
import '../../../support/test_app.dart';
import '../invoices/samples.dart' as invoices;
import '../orders/orders_fixtures.dart';
import '../wallet/samples.dart';

/// What a controller watches of the session is worked out from it, so it follows a change only when it runs again: at the next
/// event, or with the next frame. These tests act in between.
void main() {
  const over = ApiFailure(status: 401, code: ApiCodes.unauthorized);

  group('an answer in the turn in which the session ends', () {
    test('leaves no price of a merchant behind', () async {
      final held = _HeldCatalog();
      final app = TestApp(overrides: [catalogRepositoryProvider.overrideWithValue(held)]);
      await app.signIn(AccountFamily.client);
      app.watch(ownPriceProvider(7));
      await pumpEventQueue();
      held.prices.complete({7: Money.parse('3.5', 'USD')});
      app.container.read(sessionSignalsProvider).end(over);
      await pumpEventQueue();
      expect(app.container.read(ownPricesProvider), isEmpty);
    });

    for (final answers in [true, false]) {
      test('leaves the order form closed when its service is ${answers ? 'read' : 'refused'}', () async {
        final held = _HeldCatalog();
        final app = TestApp(overrides: [catalogRepositoryProvider.overrideWithValue(held)]);
        app.api.reply('GET', '/client/wallet', contractRoute('GET', '/client/wallet').example);
        await app.signIn(AccountFamily.client);
        app.watch(orderFormProvider(42));
        await pumpEventQueue();
        answers
            ? held.orderable.complete(MerchantServiceDetailDto.fromJson(serviceAnswer()).toDomain())
            : held.orderable.completeError(over);
        app.container.read(sessionSignalsProvider).end(over);
        await pumpEventQueue();
        expect(app.container.read(orderFormProvider(42)), isA<OrderFormUnavailable>());
      });
    }

    test('does not bring a top-up back on screen', () async {
      final held = _HeldTopUps();
      final app = TestApp(overrides: [topUpRepositoryProvider.overrideWithValue(held)]);
      await app.signIn(AccountFamily.store);
      app
        ..watch(topUpProvider(42))
        ..watch(topUpCancelProvider(42));
      await pumpEventQueue();
      final cancelling = app.container.read(topUpCancelProvider(42).notifier).cancel();
      held.cancelled.complete(TopUpDto.fromJson(topUpJson(status: 'cancelled')).toDomain());
      app.container.read(sessionSignalsProvider).end(over);
      expect(await cancelling, isNull);
      await pumpEventQueue();
      expect(app.container.read(topUpProvider(42)).value, isNull);
    });

    test('does not bring the preferences back on screen', () async {
      final held = _HeldPreferences();
      final app = TestApp(overrides: [notificationsRepositoryProvider.overrideWithValue(held)]);
      await app.signIn(AccountFamily.client);
      app
        ..watch(notificationPreferencesProvider)
        ..watch(saveNotificationPreferencesProvider);
      await pumpEventQueue();
      final saving = app.container
          .read(saveNotificationPreferencesProvider.notifier)
          .save(threshold: '99', email: const {});
      held.saved.complete(held.kept);
      app.container.read(sessionSignalsProvider).end(over);
      await saving;
      await pumpEventQueue();
      expect(app.container.read(notificationPreferencesProvider).value, isNull);
    });
  });

  // The buttons hold their controllers from the frame before.
  group('a press in the turn in which the account gets another rank', () {
    /// The outcome of [press], which happens as soon as the session says that the account is of the family [next] now.
    Future<T> pressAt<T>(TestApp app, AccountFamily next, Future<T> Function() press) async {
      final pressed = Completer<T>();
      app.container.listen(sessionControllerProvider, (_, session) {
        if (session is SignedIn && session.account.family == next && !pressed.isCompleted) pressed.complete(press());
      });
      // The cookies tell the family: those of the old one have to go.
      await app.container.read(sessionCookiesProvider).clearSession();
      await app.signIn(next);
      return pressed.future;
    }

    /// The button works again, and the person is told that this is nothing for the account any more.
    void expectRefused(ActionState<Object?> state) => expect(state.failure?.code, ApiCodes.rankNotAllowed);

    test('sends no top-up, receipt or cancellation', () async {
      final wallet = RetailWalletDto.fromJson(walletJson()).toDomain() as RetailWallet;
      final method = PaymentMethodDto.fromJson(methodJson()).toDomain();
      final app = TestApp();
      await app.signIn(AccountFamily.store);
      app
        ..watch(topUpFormProvider)
        ..watch(topUpReceiptProvider(42))
        ..watch(topUpCancelProvider(42));
      final form = app.container.read(topUpFormProvider.notifier);
      final receipt = app.container.read(topUpReceiptProvider(42).notifier);
      final cancellation = app.container.read(topUpCancelProvider(42).notifier);
      await pressAt(
        app,
        AccountFamily.client,
        () => Future.wait([
          form.send(wallet: wallet, method: method, amount: '20'),
          receipt.send(fileId: 5),
          cancellation.cancel(),
        ]),
      );
      expectRefused(app.container.read(topUpFormProvider));
      expectRefused(app.container.read(topUpReceiptProvider(42)));
      expectRefused(app.container.read(topUpCancelProvider(42)));
    });

    test('sends no invoice or receipt', () async {
      final method = PaymentMethodDto.fromJson(invoices.methodJson()).toDomain();
      final invoice = InvoiceDetailDto.fromJson(invoices.detailJson()).toDomain();
      final app = TestApp();
      await app.signIn(AccountFamily.client);
      app
        ..watch(invoiceFormProvider)
        ..watch(invoiceReceiptProvider(312));
      final form = app.container.read(invoiceFormProvider.notifier);
      final receipt = app.container.read(invoiceReceiptProvider(312).notifier);
      await pressAt(
        app,
        AccountFamily.store,
        () => Future.wait([form.send(method: method, amount: '250'), receipt.send(invoice, fileId: 5)]),
      );
      expectRefused(app.container.read(invoiceFormProvider));
      expectRefused(app.container.read(invoiceReceiptProvider(312)));
    });

    test('sets two-step sign-in up for the account as it is now', () async {
      final app = TestApp();
      await app.signIn(AccountFamily.client);
      app.watch(twoFactorProvider);
      app.api.example('POST', '/store/v1/me/2fa/setup');
      final controller = app.container.read(twoFactorProvider.notifier);
      await pressAt(app, AccountFamily.store, controller.setUp);
      final state = app.container.read(twoFactorProvider);
      expect(state.action.isRunning, isFalse);
      expect(state.setup, isNotNull);
    });
  });
}

/// A catalog whose answers wait for the test.
final class _HeldCatalog implements CatalogRepository {
  final prices = Completer<Map<int, Money>>();
  final orderable = Completer<MerchantServiceDetail>();

  @override
  Future<Map<int, Money>> ownPrices(List<int> ids, {RequestCancellation? cancellation}) => prices.future;

  @override
  Future<MerchantServiceDetail> merchantService(int id, {RequestCancellation? cancellation}) => orderable.future;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _HeldTopUps implements TopUpRepository {
  final cancelled = Completer<TopUp>();

  @override
  Future<TopUp> topUp(int id, {RequestCancellation? cancellation}) async => TopUpDto.fromJson(topUpJson()).toDomain();

  @override
  Future<TopUp> cancel(int id, {required String idempotencyKey}) => cancelled.future;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _HeldPreferences implements NotificationsRepository {
  final saved = Completer<NotificationPreferences>();
  final NotificationPreferences kept = NotificationPreferencesDto.fromJson(
    contractRoute('GET', '/client/notification-preferences').example! as Map<String, dynamic>,
  ).toDomain();

  @override
  Future<NotificationPreferences> preferences({RequestCancellation? cancellation}) async => kept;

  @override
  Future<NotificationPreferences> savePreferences(PreferencesChange change) => saved.future;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
