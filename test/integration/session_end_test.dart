import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/antibot/human_check.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/idempotency/idempotency_keys.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/dio_api_client.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/catalog/application/merchant_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/application/toast_controller.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/notifications/domain/notification_toast.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/support/application/new_ticket_controllers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/domain/wallet_rules.dart';

import '../support/test_app.dart' show FakeLauncher;
import 'support/local_backend.dart';
import 'support/real_app.dart';

const _newPassword = 'A-Longer-Passphrase-77';

void main() {
  late final backend = LocalBackend.instance;

  /// `LocalBackend.newAccount`, with an address of its own: the API counts password links per address, and every test on this
  /// machine would share one.
  Future<TestAccount> newAccount({bool isMerchant = false}) async {
    final email = LocalBackend.freshEmail(isMerchant ? 'merchant' : 'retail');
    final rank = isMerchant ? 'merchant' : 'retail';
    final id = await backend.staff('createAccount', [
      {'email': email, 'rank': rank},
    ]);
    final link = await backend.mailedLink(email, path: '/set-password');
    const password = 'Integration-Test-5937';
    final dio = Dio(BaseOptions(headers: {'Origin': backend.environment.shopOrigin}))
      ..httpClientAdapter = PhoneNetwork();
    await dio.postUri<void>(
      backend.environment.apiBaseUrl.resolve('/client/auth/password/reset'),
      data: {'token': Uri.parse(link).queryParameters['token'], 'password': password},
    );
    return (id: id! as int, email: email, password: password, isMerchant: isMerchant);
  }

  /// Adds money to the wallet of [account], of whichever kind its rank has.
  Future<void> credit(TestAccount account, String amount) async {
    if (!account.isMerchant) await backend.staff('ensureStoreWallet', []);
    await backend.staff('creditAccount', [account.id, amount]);
  }

  /// A retail order, paid from the balance through the public checkout routes: the app has no controller for those yet.
  Future<void> buyFromBalance(RealApp app, TestAccount account) async {
    final service = (await backend.staff('storeService', ['blacklist-status-gsma']))! as Map<String, dynamic>;
    final api = app.container.read(apiClientProvider);
    final token = await api.write(
      WriteMethod.post,
      '/store/v1/checkout-sessions',
      decode: (json) => (json! as Map<String, dynamic>)['token'] as String,
      body: {
        'serviceId': service['id'],
        'email': account.email,
        'country': 'US',
        'inputs': {'imei': '490154203237518'},
      },
      options: const WriteOptions(humanToken: LocalBackend.humanToken, endsSession: false),
    );
    await api.run(
      WriteMethod.post,
      '/store/v1/checkout-sessions/$token/consents',
      body: {
        'consents': [
          for (final purpose in ['terms', 'privacy', 'withdrawal_waiver']) {'purpose': purpose, 'granted': true},
        ],
      },
    );
    await api.run(
      WriteMethod.post,
      '/store/v1/checkout-sessions/$token/balance-payment',
      options: WriteOptions(idempotencyKey: IdempotencyKeys().keyFor(token)),
    );
  }

  /// A merchant's order through the order form, for a service delivered from stock.
  Future<void> orderFromStock(RealApp app) async {
    final id = (await backend.staff('serviceIdByCode', ['SRV-Z3X-10']))! as int;
    await backend.staff('ensureStock', [id, 5]);
    final form = orderFormProvider(id);
    app.watch(form);
    await app.waitFor(form, (state) => state is OrderFormOpen);
    app.container.read(form.notifier).setField('account', 'integration-user');
    expect(app.container.read(form.notifier).proceed(), isNull);
    await app.container.read(form.notifier).place();
    final open = app.container.read(form) as OrderFormOpen;
    expect((open.refusal, open.placedOrderId != null), (null, true));
  }

  /// Gives [account] money, a notification, an order and a ticket, and returns the screens that show them.
  Future<_Screens> fill(RealApp app, TestAccount account, {String amount = '137.2500'}) async {
    await credit(account, amount);
    final screens = _Screens(app, account.isMerchant);
    final connection = app.container.read(accountStreamProvider)!;
    await _open(connection);

    final title = 'Private ${account.id}';
    await backend.staff('sendCampaign', [
      {
        'to': {'type': 'account', 'id': account.id},
        'title': title,
        'body': 'Only for this account.',
      },
    ]);
    await app.waitFor(
      notificationListProvider(NotificationView.all),
      (list) => list.value?.items.any((item) => item.title == title) ?? false,
    );

    if (account.isMerchant) {
      await orderFromStock(app);
    } else {
      await buyFromBalance(app, account);
    }

    app.watch(newTicketProvider);
    final ticket = await app.container
        .read(newTicketProvider.notifier)
        .send(AccountTicketForm(subject: 'Question of ${account.id}', message: 'Please look at my account.'));
    expect(ticket, isNotNull, reason: '${app.container.read(newTicketProvider).failure}');

    expect(await app.container.read(walletProvider.notifier).refresh(), isNull);
    final orders = account.isMerchant ? merchantOrdersProvider : retailOrdersProvider;
    await app.waitFor(orders, (list) => screens.facts(list).isNotEmpty);
    expect(await app.container.read(ticketListProvider.notifier).refresh(), isNull);
    await app.waitFor(unreadCountProvider, (count) => count != null && count > 0);
    expect(screens.shownNow().map((fact) => fact.$1).toSet(), containsAll(_Screens.private));
    return screens;
  }

  /// The stored session is gone, nothing private is left on any screen and the live stream of the account is closed.
  Future<void> expectNothingLeft(RealApp app, _Screens screens, LiveConnection old) async {
    expect(app.container.read(accountProvider), isNull);
    expect(screens.shownNow(), isEmpty);
    expect(app.container.read(walletProvider).hasValue, isFalse);
    expect(app.container.read(ticketListProvider).hasValue, isFalse);
    expect(app.container.read(notificationListProvider(NotificationView.all)).hasValue, isFalse);
    expect(app.container.read(unreadCountProvider), isNull);
    expect(app.container.read(unreadTicketsProvider), isFalse);
    expect(app.container.read(homeBalanceProvider), isA<HomeSignedOut>());
    expect(app.container.read(accountStreamProvider), isNull);
    expect(old.status, LiveStatus.idle);
    // The stored cookies are removed just after the state says so, with nothing to watch for it.
    final cookies = app.container.read(sessionCookiesProvider);
    for (var i = 0; i < 100 && await cookies.csrfToken() != null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect((await cookies.family(), await cookies.csrfToken()), (null, null));
  }

  ApiFailure reasonOf(RealApp app) => (app.session as SignedOut).endedBy! as ApiFailure;

  group('against the local backend', skip: LocalBackend.skip, () {
    for (final isMerchant in [false, true]) {
      final who = isMerchant ? 'a merchant' : 'a customer';

      test('$who changes the password on one phone, and the other one is signed out and forgets everything', () async {
        final account = await newAccount(isMerchant: isMerchant);
        final here = RealApp();
        final there = RealApp();
        await here.signIn(account);
        await there.signIn(account);
        final screens = await fill(there, account);
        final stream = there.container.read(accountStreamProvider)!;

        here.watch(passwordChangeProvider);
        await here.container
            .read(passwordChangeProvider.notifier)
            .change(current: account.password, next: _newPassword, confirmation: _newPassword);
        expect(here.container.read(passwordChangeProvider).failure, isNull);

        final refused = await there.container.read(walletProvider.notifier).refresh();
        expect(refused, isA<ApiFailure>());
        expect(reasonOf(there).code, ApiCodes.unauthorized);
        await expectNothingLeft(there, screens, stream);

        // The phone that made the change stays signed in.
        expect(here.session, isA<SignedIn>());
        expect(await here.loaded(walletProvider), isNotNull);

        await there.submitPassword(account.email, account.password);
        expect((there.container.read(passwordSignInProvider).failure! as ApiFailure).code, wrongCredentialsCode);
        await there.submitPassword(account.email, _newPassword);
        expect(there.session, isA<SignedIn>());
        await there.waitFor(walletProvider, (wallet) => wallet.hasValue);
        await _open(there.container.read(accountStreamProvider)!);
      });

      test('$who is suspended by the team, cannot sign in, and signs in again once active', () async {
        final account = await newAccount(isMerchant: isMerchant);
        final app = RealApp();
        await app.signIn(account);
        final screens = await fill(app, account);
        final stream = app.container.read(accountStreamProvider)!;
        final balance = app.container.read(walletProvider).requireValue.balance;

        await backend.staff('setAccountStatus', [account.id, 'suspended']);
        await app.container.read(walletProvider.notifier).refresh();
        expect(app.session, isA<SignedOut>());
        expect(reasonOf(app).code, ApiCodes.unauthorized);
        await expectNothingLeft(app, screens, stream);

        await app.submitPassword(account.email, account.password);
        expect(app.session, isA<SignedOut>());
        expect((app.container.read(passwordSignInProvider).failure! as ApiFailure).code, ApiCodes.accountSuspended);

        await backend.staff('setAccountStatus', [account.id, 'active']);
        await app.submitPassword(account.email, account.password);
        expect(app.session, isA<SignedIn>());
        await app.waitFor(walletProvider, (wallet) => wallet.value?.balance == balance);
        await _open(app.container.read(accountStreamProvider)!);
      });
    }

    test('the team turns a customer into a merchant and back while the wallet and the live stream are open', () async {
      final account = await newAccount();
      final app = RealApp();
      await app.signIn(account);
      await credit(account, '41.5000');
      final service = (await backend.staff('serviceIdByCode', ['SRV-Z3X-10']))! as int;
      app
        ..watch(walletProvider)
        ..watch(notificationFeedProvider)
        ..watch(ownPriceProvider(service));

      for (final rank in ['merchant', 'retail']) {
        final stream = app.container.read(accountStreamProvider)!;
        await _open(stream);
        await backend.staff('changeRank', [account.id, rank]);
        // Nothing is asked: the API closes the stream, and the app finds out when it opens it again.
        await app.waitFor(sessionControllerProvider, (state) => state is SignedOut);
        expect(reasonOf(app).code, ApiCodes.unauthorized);
        expect(app.container.read(accountStreamProvider), isNull);
        expect(app.container.read(walletProvider).hasValue, isFalse);
        expect(stream.status, LiveStatus.idle);

        await app.signIn(account);
        final merchant = rank == 'merchant';
        expect(app.container.read(accountProvider)!.family, merchant ? AccountFamily.client : AccountFamily.store);
        final wallet = await app.waitFor(walletProvider, (wallet) => wallet.hasValue);
        expect(wallet.requireValue, merchant ? isA<MerchantWallet>() : isA<RetailWallet>());
        expect(wallet.requireValue.balance, Money.parse('41.5', wallet.requireValue.balance.currency));
        await _open(app.container.read(accountStreamProvider)!);

        final refusedOrders = merchant ? retailOrdersProvider : merchantOrdersProvider;
        app.watch(refusedOrders);
        expect((app.container.read(refusedOrders).error! as ApiFailure).code, ApiCodes.rankNotAllowed);
        final orders = merchant ? merchantOrdersProvider : retailOrdersProvider;
        app.watch(orders);
        await app.waitFor(orders, (list) => list.hasValue);

        final list = merchantPriceListProvider(MerchantPriceQuery());
        app.watch(list);
        if (merchant) {
          final page = await app.waitFor(list, (list) => !list.isLoading);
          expect(page.requireValue.items, isNotEmpty);
          await app.waitFor(ownPriceProvider(service), (price) => price is OwnPrice);
        } else {
          expect((app.container.read(list).error! as ApiFailure).code, ApiCodes.rankNotAllowed);
          expect(app.container.read(ownPriceProvider(service)), isA<PublicPrice>());
        }
      }
    });

    test(
      'a merchant with a temporary password sets a new one before the account opens, also after a restart',
      () async {
        final account = await newAccount(isMerchant: true);
        final app = RealApp();
        await app.signIn(account);
        app.watch(walletProvider);
        await app.loaded(walletProvider);
        final temporary = (await backend.staff('temporaryPassword', [account.id]))! as String;
        await app.container.read(walletProvider.notifier).refresh();
        expect(reasonOf(app).code, ApiCodes.unauthorized);

        final phone = _Phone();
        await phone.signIn(account.email, temporary);
        expect((phone.session as SignInPending).step, SignInStep.newPassword);
        expect(phone.container.read(accountStreamProvider), isNull);

        // The app is closed in the middle of the step: it must not open the account without the new password.
        phone.container.dispose();
        final restarted = _Phone(phone.store);
        final state = await restarted.settled();
        expect(state, isA<SignedOut>());

        await restarted.signIn(account.email, temporary);
        expect((restarted.session as SignInPending).step, SignInStep.newPassword);
        restarted.watch(walletProvider);
        expect((restarted.container.read(walletProvider).error! as ApiFailure).code, ApiCodes.unauthorized);
        restarted.watch(newPasswordProvider);
        final form = restarted.container.read(newPasswordProvider.notifier);
        await form.submit(temporary, temporary);
        expect(restarted.container.read(newPasswordProvider).failure, isA<Failure>());
        expect(restarted.session, isA<SignInPending>());
        await form.submit(_newPassword, _newPassword);
        expect(restarted.container.read(newPasswordProvider).failure, isNull);
        expect(restarted.container.read(accountProvider)!.mustChangePassword, isFalse);
        await restarted.waitFor(walletProvider, (wallet) => wallet.value is MerchantWallet);
        await _open(restarted.container.read(accountStreamProvider)!);
      },
    );

    test('closes the app and opens it again, and the account is there until the session is over', () async {
      for (final isMerchant in [false, true]) {
        final account = await newAccount(isMerchant: isMerchant);
        final first = _Phone();
        await first.signIn(account.email, account.password);
        expect(first.session, isA<SignedIn>());
        first.container.dispose();

        final second = _Phone(first.store);
        expect(await second.settled(), isA<SignedIn>());
        expect(second.container.read(accountProvider)!.id, account.id);
        await _open(second.container.read(accountStreamProvider)!);
        // A write after the restart: the stored cookies are enough for the CSRF check too.
        await second.container
            .read(sessionControllerProvider.notifier)
            .updateProfile(const ProfileChanges(name: 'After Restart'));
        expect(second.container.read(accountProvider)!.name, 'After Restart');
        expect(second.network.paths.where((path) => path.contains('/auth/sign-in')), isEmpty);
        await second.container.read(sessionControllerProvider.notifier).signOut();
        second.container.dispose();

        final third = _Phone(first.store);
        expect(await third.settled(), isA<SignedOut>().having((state) => state.endedBy, 'endedBy', isNull));

        // The session ends while the app is closed.
        await third.signIn(account.email, account.password);
        third.container.dispose();
        await backend.staff('setAccountStatus', [account.id, 'suspended']);
        final fourth = _Phone(first.store);
        expect(await fourth.settled(), isA<SignedOut>());
        expect(await fourth.container.read(sessionCookiesProvider).family(), isNull);
      }
    });

    test('the live stream rests while the app is away, ends with a sign-out and follows the next account', () async {
      final first = await newAccount();
      final next = await newAccount(isMerchant: true);
      final phone = _Phone();
      int streams(String path) => phone.network.paths.where((asked) => asked.endsWith(path)).length;
      await phone.signIn(first.email, first.password);
      final all = notificationListProvider(NotificationView.all);
      phone
        ..watch(notificationFeedProvider)
        ..watch(all);
      final activity = phone.container.read(appActiveProvider.notifier);
      final stream = phone.container.read(accountStreamProvider)!;
      await _open(stream);

      activity.report(active: false);
      expect(stream.status, LiveStatus.idle);
      await backend.staff('sendCampaign', [
        {
          'to': {'type': 'account', 'id': first.id},
          'title': 'While away',
          'body': 'Sent while the app was in the background.',
        },
      ]);
      expect(streams('/store/v1/me/stream'), 1);
      activity.report(active: true);
      await _open(stream);
      await phone.waitFor(all, (list) => list.value?.items.any((item) => item.title == 'While away') ?? false);
      expect(streams('/store/v1/me/stream'), 2);

      await phone.container.read(sessionControllerProvider.notifier).signOut();
      expect(phone.container.read(accountStreamProvider), isNull);
      expect(stream.status, LiveStatus.idle);
      // Coming back to the front while signed out opens nothing.
      activity
        ..report(active: false)
        ..report(active: true);

      await phone.signIn(next.email, next.password);
      final second = phone.container.read(accountStreamProvider)!;
      expect(second, isNot(same(stream)));
      await _open(second);
      // The new stream waits a few seconds before it opens again, far longer than a stream left over would take.
      activity
        ..report(active: false)
        ..report(active: true);
      await _open(second);
      expect((streams('/store/v1/me/stream'), streams('/client/stream')), (2, 2));
      expect(stream.status, LiveStatus.idle);
    });

    test('a person who signs out is not told that the session ended, whatever else is answered meanwhile', () async {
      final account = await newAccount();
      final phone = _Phone();
      await phone.signIn(account.email, account.password);
      phone.watch(walletProvider);
      await phone.waitFor(walletProvider, (wallet) => wallet.hasValue);
      final reasons = <Failure?>[];
      phone.container.listen(sessionControllerProvider, (_, state) {
        if (state is SignedOut) reasons.add(state.endedBy);
      });
      // The API has ended the session and its answer is still on the way when the wallet is read again, as a live event or
      // a return to the app would do.
      phone.network.beforeSignOutAnswer = () => phone.container.read(walletProvider.notifier).refresh();

      await phone.container.read(sessionControllerProvider.notifier).signOut();

      expect(reasons, everyElement(isNull));
    });

    for (final merchantFirst in [false, true]) {
      final (before, after) = merchantFirst ? ('a merchant', 'a customer') : ('a customer', 'a merchant');

      test('$before signs out and $after signs in on the same phone and never sees anything of the first', () async {
        final first = await newAccount(isMerchant: merchantFirst);
        final second = await newAccount(isMerchant: !merchantFirst);
        await credit(second, '12.0000');
        final app = RealApp();
        await app.signIn(first);
        final screens = await fill(app, first);
        final theirs = screens.history.expand((facts) => facts).toSet();
        final stream = app.container.read(accountStreamProvider)!;

        // Answers are still on their way when the person signs out.
        final late = [
          app.container.read(walletProvider.notifier).refresh(),
          app.container.read(ticketListProvider.notifier).refresh(),
          app.container.read(notificationListProvider(NotificationView.all).notifier).refresh(),
          app.container.read(unreadCountProvider.notifier).refresh(),
        ];
        // Until the app says so, the first person is still signed in and may still get answers.
        var from = -1;
        app.container.listen(sessionControllerProvider, (_, state) {
          if (state is SignedOut && from < 0) from = screens.history.length;
        });
        await app.container.read(sessionControllerProvider.notifier).signOut();
        expect((app.session as SignedOut).endedBy, isNull);
        await expectNothingLeft(app, screens, stream);

        await app.signIn(second);
        final theirOwn = _Screens(app, !merchantFirst);
        await Future.wait(late);
        final wallet = await app.waitFor(walletProvider, (wallet) => wallet.hasValue);
        expect(wallet.requireValue.balance, Money.parse('12', wallet.requireValue.balance.currency));
        await _open(app.container.read(accountStreamProvider)!);
        await app.waitFor(ticketListProvider, (list) => list.hasValue);
        await app.waitFor(notificationListProvider(NotificationView.all), (list) => list.hasValue);
        await app.waitFor(unreadCountProvider, (count) => count != null);

        final seen = [...screens.history.skip(from), ...theirOwn.history].expand((facts) => facts).toSet();
        expect(seen.intersection(theirs), isEmpty);
        expect(seen, contains(('account', second.id)));
      });
    }
  });
}

/// Waits until [connection] is open.
Future<void> _open(LiveConnection connection) async {
  if (connection.status == LiveStatus.open) return;
  await connection.statusChanges
      .firstWhere((status) => status == LiveStatus.open)
      .timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException('The live stream is still ${connection.status}'),
      );
}

/// One thing of an account that a screen shows.
typedef _Fact = (String, Object);

/// The private screens of an app, and every state each of them went through.
final class _Screens {
  _Screens(this.app, bool isMerchant)
    : _watched = [
        sessionControllerProvider,
        walletProvider,
        homeBalanceProvider,
        notificationListProvider(NotificationView.all),
        notificationListProvider(NotificationView.unread),
        notificationToastProvider,
        unreadCountProvider,
        ticketListProvider,
        newTicketProvider,
        if (isMerchant) merchantOrdersProvider else retailOrdersProvider,
      ] {
    for (final provider in _watched) {
      app.container.listen(provider, (_, value) => history.add(facts(value)), fireImmediately: true);
    }
  }

  /// The kinds of facts that a filled account shows.
  static const private = {'account', 'wallet', 'notice', 'unread', 'ticket', 'order'};

  final RealApp app;
  final List<ProviderListenable<Object?>> _watched;
  final List<Set<_Fact>> history = [];

  Set<_Fact> shownNow() => {for (final provider in _watched) ...facts(app.container.read(provider))};

  Set<_Fact> facts(Object? state) => switch (state) {
    SignedIn(:final account) => {('account', account.id), ('email', account.email)},
    AsyncValue(value: final Wallet wallet) => {('wallet', wallet.balance)},
    HomeAvailable(:final available) => {('wallet', available)},
    AsyncValue(value: PagedState(:final List<Object?> items)) => _rows(items),
    ItemToast(:final title) => {('notice', title)},
    final int count when count > 0 => {('unread', count)},
    ActionDone(value: SentTicket(:final number)) => {('ticket', number)},
    _ => const {},
  };

  Set<_Fact> _rows(List<Object?> rows) => {
    for (final row in rows)
      ...switch (row) {
        NotificationItem(:final title) => {('notice', title)},
        TicketRow(:final number) => {('ticket', number)},
        MerchantOrder(:final id) => {('order', id)},
        RetailOrder(:final id) => {('order', id)},
        _ => const <_Fact>{},
      },
  };
}

/// A phone whose stored secrets outlive the app, and which notes what it asks the API for: `RealApp` offers neither.
final class _Phone {
  _Phone([MemorySecureStore? store]) : store = store ?? MemorySecureStore() {
    final environment = LocalBackend.instance.environment;
    container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        environmentProvider.overrideWithValue(environment),
        secureStoreProvider.overrideWithValue(this.store),
        jsonStoreProvider.overrideWithValue(MemoryJsonStore()),
        humanCheckProvider.overrideWithValue(const _DevelopmentCheck()),
        externalLauncherProvider.overrideWithValue(FakeLauncher()),
        apiClientProvider.overrideWith(
          (ref) => DioApiClient(
            baseUrl: environment.apiBaseUrl,
            shopOrigin: environment.shopOrigin,
            cookies: ref.watch(sessionCookiesProvider),
            signals: ref.watch(sessionSignalsProvider),
            adapter: network,
          ),
        ),
      ],
    );
  }

  final MemorySecureStore store;
  final _NotingNetwork network = _NotingNetwork();
  late final ProviderContainer container;

  SessionState get session => container.read(sessionControllerProvider);

  void watch(ProviderListenable<Object?> provider) => container.listen(provider, (_, _) {}).read();

  Future<T> waitFor<T>(ProviderListenable<T> provider, bool Function(T value) test) {
    final found = Completer<T>();
    container.listen(provider, (_, value) {
      if (!found.isCompleted && test(value)) found.complete(value);
    }, fireImmediately: true);
    return found.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => throw TimeoutException('$provider still has ${container.read(provider)}'),
    );
  }

  /// The session once the app has looked for a stored one.
  Future<SessionState> settled() => waitFor(sessionControllerProvider, (state) => state is! SessionRestoring);

  Future<void> signIn(String email, String password) async {
    await waitFor(sessionControllerProvider, (state) => state is SignedOut);
    watch(passwordSignInProvider);
    await container.read(passwordSignInProvider.notifier).submit(email, password);
  }
}

final class _NotingNetwork implements HttpClientAdapter {
  final PhoneNetwork _phone = PhoneNetwork();
  final List<String> paths = [];

  /// Runs once, after the API has answered a sign-out and before the app hears of it.
  Future<Object?> Function()? beforeSignOutAnswer;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.path);
    final answer = await _phone.fetch(options, requestStream, cancelFuture);
    if (options.uri.path.endsWith('/auth/logout')) {
      final meanwhile = beforeSignOutAnswer;
      beforeSignOutAnswer = null;
      await meanwhile?.call();
    }
    return answer;
  }

  @override
  void close({bool force = false}) => _phone.close(force: force);
}

final class _DevelopmentCheck implements HumanCheck {
  const _DevelopmentCheck();

  @override
  Future<String> token() async => LocalBackend.humanToken;
}
