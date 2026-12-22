import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/merchant_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_refusal.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

void main() {
  late final backend = LocalBackend.instance;

  /// A merchant signed in on one phone, with [money] in the wallet.
  Future<(RealApp, TestAccount)> merchant(String money) async {
    final account = await backend.newAccount(isMerchant: true);
    if (money != '0') await backend.staff('creditAccount', [account.id, money]);
    final app = RealApp();
    await app.signIn(account);
    app.watch(walletProvider);
    return (app, account);
  }

  Future<int> serviceId(String code) async => (await backend.staff('serviceIdByCode', [code]))! as int;

  group('against the local backend', skip: LocalBackend.skip, () {
    test('a merchant reads the prices and fills in every kind of order form', () async {
      const rules = {
        'vodafone-uk-iphone-unlock': {'min': 2, 'max': 50},
        'ee-uk-unlock': {
          'options': [5, 10, 25],
        },
        'orange-france-unlock': {'min': 5, 'max': 5},
      };
      final ids = <String, int>{};
      for (final MapEntry(:key, :value) in rules.entries) {
        final service = (await backend.staff('ensureQuantityRule', [key, value]))! as Map<String, dynamic>;
        ids[key] = service['id'] as int;
      }
      final range = ids['vodafone-uk-iphone-unlock']!;
      final packs = ids['ee-uk-unlock']!;
      final exact = ids['orange-france-unlock']!;
      final textService = await serviceId('SRV-Z3X-10');
      final fileService = await serviceId('FIL-SAM-CMB');
      final disabled = await serviceId('IMEI-XIA-MI');
      final (app, _) = await merchant('500');

      final everything = merchantPriceListProvider(MerchantPriceQuery());
      app.watch(everything);
      final list = await app.waitFor(everything, (value) => value.hasValue);
      final services = list.requireValue.items;
      expect(services.length, list.requireValue.total);
      expect(services.map((service) => service.id), containsAll([range, packs, exact, textService, fileService]));
      expect(services.map((service) => service.id), isNot(contains(disabled)));

      final wanted = services.firstWhere((service) => service.id == range);
      for (final query in [
        MerchantPriceQuery(search: wanted.name),
        MerchantPriceQuery(type: wanted.type, sort: PriceListSort.name),
        MerchantPriceQuery(categoryId: wanted.category.id, sort: PriceListSort.type),
      ]) {
        final filtered = merchantPriceListProvider(query);
        app.watch(filtered);
        final found = (await app.waitFor(filtered, (value) => !value.isLoading)).requireValue.items;
        expect(found.map((service) => service.id), contains(range), reason: '${query.search} ${query.type}');
      }

      app.watch(priceExportProvider);
      final file = await app.container.read(priceExportProvider.notifier).export(MerchantPriceQuery());
      expect(app.container.read(priceExportProvider).failure, isNull);
      expect(const LineSplitter().convert(utf8.decode(file!.bytes)).length, services.length + 1);

      // What a card of the public shop shows to this account.
      for (final id in [range, packs, disabled]) {
        app.watch(ownPriceProvider(id));
      }
      for (final id in [range, packs]) {
        final own = await app.waitFor(ownPriceProvider(id), (price) => price is! PendingPrice);
        expect(own, OwnPriceState.own(services.firstWhere((service) => service.id == id).price));
      }
      expect(
        await app.waitFor(ownPriceProvider(disabled), (price) => price is! PendingPrice),
        const OwnPriceState.unavailable(),
      );

      Future<OrderFormOpen> open(int id) async {
        final form = orderFormProvider(id);
        app.watch(form);
        return (await app.waitFor(form, (state) => state is! OrderFormLoading)) as OrderFormOpen;
      }

      OrderFormOpen now(int id) => app.container.read(orderFormProvider(id)) as OrderFormOpen;

      /// The form refuses [quantity] and [inputs], and so does the API, at the same box.
      Future<void> refusedByBoth(int id, String box, {String? quantity, Map<String, String> inputs = const {}}) async {
        final form = app.container.read(orderFormProvider(id).notifier);
        final good = now(id).draft;
        if (quantity != null) form.setQuantity(quantity);
        for (final MapEntry(:key, :value) in inputs.entries) {
          form.setField(key, value);
        }
        expect(form.proceed(), box, reason: 'the form takes $quantity $inputs');
        expect(now(id).step, OrderStep.details);
        final body = {
          ...good.body,
          if (quantity != null) 'quantity': int.parse(quantity),
          if (inputs.isNotEmpty) 'inputs': inputs,
        };
        await expectLater(
          app.container.read(ordersRepositoryProvider).place(body, idempotencyKey: 'bad-${Random().nextInt(1 << 32)}'),
          throwsA(
            isA<ApiFailure>()
                .having((failure) => failure.status, 'status of $body', 422)
                .having((failure) => failure.fields.map((field) => field.field), 'boxes of $body', contains(box)),
          ),
        );
        form.setQuantity(good.quantityText);
        for (final key in inputs.keys) {
          form.setField(key, good.values[key] ?? '');
        }
      }

      for (final (id, typed, good, bad) in [
        (range, '2', '3', ['1', '51']),
        (packs, '5', '10', ['7', '50']),
        (exact, '5', '5', <String>[]),
      ]) {
        final form = await open(id);
        expect(form.draft.quantityText, typed);
        expect(form.draft.needsDetails, isTrue);
        final notifier = app.container.read(orderFormProvider(id).notifier)
          ..setQuantity(good)
          ..setField('imei', _imei());
        for (final quantity in bad) {
          await refusedByBoth(id, quantityBox, quantity: quantity);
        }
        await refusedByBoth(id, inputBox('imei'), inputs: {'imei': '490154203237519'});
        await refusedByBoth(id, inputBox('imei'), inputs: {'imei': ''});
        expect(notifier.proceed(), isNull);
        final review = now(id);
        expect(review.step, OrderStep.review);
        expect(review.draft.total, form.draft.detail.service.price * int.parse(good));
        expect(review.afterOrder, review.available! - review.draft.total);
        await notifier.place();
        expect(now(id).refusal, isNull);
        final order = (await app.container.read(ordersRepositoryProvider).merchantOrder(now(id).placedOrderId!)).order;
        expect((order.quantity, order.totalPrice), (int.parse(good), review.draft.total));
      }

      final text = await open(textService);
      final textKey = text.draft.detail.fields.single.key;
      expect(text.draft.needsDetails, isTrue);
      await refusedByBoth(textService, inputBox(textKey), inputs: {textKey: ''});
      await refusedByBoth(textService, inputBox(textKey), inputs: {textKey: 'x' * 501});

      // A file service: the file goes up first, the order names it, and it comes back as it was.
      final filed = await open(fileService);
      expect((filed.draft.detail.service.type, filed.draft.takesFile), (ServiceType.file, true));
      expect(filed.draft.detail.fields, isEmpty);
      final form = app.container.read(orderFormProvider(fileService).notifier);
      expect(form.proceed(), fileBox);
      await expectLater(
        app.container.read(ordersRepositoryProvider).place(filed.draft.body, idempotencyKey: 'no-file-$fileService'),
        throwsA(isA<ApiFailure>().having((failure) => failure.status, 'status', 422)),
      );
      const slot = (name: 'order', use: FileUse.orderInput);
      app.watch(fileUploadProvider(slot));
      final bytes = utf8.encode('firmware dump ${Random().nextInt(1 << 32)}');
      await app.container
          .read(fileUploadProvider(slot).notifier)
          .upload(UploadFile(name: 'dump.bin', mimeType: '', bytes: bytes));
      final upload = app.container.read(fileUploadProvider(slot));
      expect(upload, isA<UploadDone>(), reason: '$upload');
      form.setFile((upload as UploadDone).file.id);
      expect(form.proceed(), isNull);
      await form.place();
      expect(now(fileService).refusal, isNull);
      final placed = await app.container.read(ordersRepositoryProvider).merchantOrder(now(fileService).placedOrderId!);
      final fileId = placed.order.inputFileId!;
      app.watch(fileDownloadProvider(fileId));
      final downloaded = await app.container.read(fileDownloadProvider(fileId).notifier).download();
      expect(app.container.read(fileDownloadProvider(fileId)).failure, isNull);
      expect(downloaded!.bytes, bytes);

      final gone = orderFormProvider(disabled);
      app.watch(gone);
      expect(await app.waitFor(gone, (state) => state is! OrderFormLoading), isA<OrderFormUnavailable>());
    });

    test('a merchant orders for an IMEI, sees it completed, asks to verify it and cancels another', () async {
      final manual = await serviceId('IMEI-ICL-LOST');
      final (app, _) = await merchant('200');
      app
        ..watch(merchantOrdersProvider)
        ..watch(orderDashboardProvider);
      expect((await app.loaded(merchantOrdersProvider)).items, isEmpty);
      expect((await app.loaded(orderDashboardProvider)).counts.total, 0);
      final before = await _wallet(app);

      final imei = _imei();
      final provider = orderFormProvider(manual);
      app.watch(provider);
      var form = (await app.waitFor(provider, (state) => state is OrderFormOpen)) as OrderFormOpen;
      final price = form.draft.detail.service.price;
      final notifier = app.container.read(provider.notifier)..setField('imei', imei);
      expect(notifier.proceed(), isNull);
      await notifier.place();
      form = app.container.read(provider) as OrderFormOpen;
      expect(form.refusal, isNull);
      final id = form.placedOrderId!;

      await app.waitFor(walletProvider, (wallet) => (wallet.value as MerchantWallet?)?.available == before - price);
      await app.waitFor(merchantOrdersProvider, (list) => list.value?.items.any((order) => order.id == id) ?? false);
      final dashboard = await app.waitFor(orderDashboardProvider, (value) => value.value?.counts.total == 1);
      expect(dashboard.requireValue.openOrders, 1);
      expect(dashboard.requireValue.latestOrders.single.id, id);
      expect(dashboard.requireValue.wallet.available, before - price);

      // The same order again is refused and leads to the open one.
      final second = orderFormProvider(manual);
      app.container.invalidate(second);
      await app.waitFor(second, (state) => state is OrderFormOpen && state.placedOrderId == null);
      final again = app.container.read(second.notifier)..setField('imei', imei);
      expect(again.proceed(), isNull);
      await again.place();
      expect(
        (app.container.read(second) as OrderFormOpen).refusal,
        isA<DuplicateOrder>().having((refusal) => refusal.orderId, 'the open order', id),
      );

      final detail = merchantOrderProvider(id);
      app.watch(detail);
      var shown = await app.loaded(detail);
      expect((shown.order.status, shown.order.imei, shown.order.totalPrice), (OrderStatus.pending, imei, price));
      expect(shown.answers.single.value, imei);
      expect(shown.events.map((event) => event.type), contains(OrderEventType.created));

      // The API sends a merchant no live event for the result of an order: the open order reads itself again instead.
      await backend.staff('completeOrder', [id, 'UNLOCK-4821-9032']);
      shown = await _completed(app, detail);
      expect(shown.order.result.code, 'UNLOCK-4821-9032');
      expect(shown.order.completedAt, isNotNull);

      expect((shown.order.canCancel, shown.order.canVerify), (false, true));
      app.watch(orderActionProvider(id));
      await app.container.read(orderActionProvider(id).notifier).verify();
      expect(app.container.read(orderActionProvider(id)), isA<ActionDone<void>>());
      final verified = await app.waitFor(detail, (value) => value.value?.order.verificationStatus != null);
      expect(verified.requireValue.order.verificationStatus, VerificationStatus.requested);
      expect(verified.requireValue.order.canVerify, isFalse);
      expect(verified.requireValue.order.verifyBlocked, VerifyBlock.alreadyRequested);
      await app.waitFor(
        merchantOrdersProvider,
        (list) => list.value?.items.any((order) => order.id == id && order.status == OrderStatus.completed) ?? false,
      );
      await app.waitFor(orderDashboardProvider, (value) => value.value?.counts.completed == 1);

      final left = await _wallet(app);
      final next = (await app.container.read(ordersRepositoryProvider).place({
        'serviceId': manual,
        'inputs': {'imei': _imei()},
      }, idempotencyKey: 'cancel-me-$id')).order.id;
      final open = merchantOrderProvider(next);
      app.watch(open);
      expect((await app.loaded(open)).order.canCancel, isTrue);
      app.watch(orderActionProvider(next));
      await app.container.read(orderActionProvider(next).notifier).cancel();
      expect(app.container.read(orderActionProvider(next)), isA<ActionDone<void>>());
      final cancelled = await app.waitFor(open, (value) => value.value?.order.status == OrderStatus.rejected);
      expect(cancelled.requireValue.order.canCancel, isFalse);
      await app.waitFor(walletProvider, (wallet) => (wallet.value as MerchantWallet?)?.available == left);
      expect(await _wallet(app), left);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('a merchant sees in the list and on the dashboard what the open order shows', () async {
      final manual = await serviceId('IMEI-ICL-LOST');
      final (app, _) = await merchant('100');
      await _online(app);
      final id = (await app.container.read(ordersRepositoryProvider).place({
        'serviceId': manual,
        'inputs': {'imei': _imei()},
      }, idempotencyKey: 'seen-${_imei()}')).order.id;
      app
        ..watch(merchantOrdersProvider)
        ..watch(orderDashboardProvider);
      expect((await app.loaded(merchantOrdersProvider)).items.single.status, OrderStatus.pending);
      expect((await app.loaded(orderDashboardProvider)).openOrders, 1);
      final detail = merchantOrderProvider(id);
      app.watch(detail);
      await app.loaded(detail);

      await backend.staff('completeOrder', [id, 'UNLOCK-0002']);
      await _completed(app, detail);
      await app.waitFor(merchantOrdersProvider, (list) => list.value?.items.single.status == OrderStatus.completed);
      await app.waitFor(orderDashboardProvider, (value) => value.value?.openOrders == 0);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('a merchant gets codes from stock at once, and a lost answer orders only once', () async {
      final stocked = await serviceId('SRV-Z3X-10');
      await backend.staff('ensureStock', [stocked, 5, 'Z3X']);
      final (app, _) = await merchant('100');
      final repository = app.container.read(ordersRepositoryProvider);
      var balance = await _wallet(app);

      for (final lost in [false, true]) {
        final provider = orderFormProvider(stocked);
        app.container.invalidate(provider);
        app.watch(provider);
        var form = (await app.waitFor(
          provider,
          (state) => state is OrderFormOpen && state.placedOrderId == null,
        )) as OrderFormOpen;
        final price = form.draft.detail.service.price;
        final notifier = app.container.read(provider.notifier)
          ..setField(form.draft.detail.fields.single.key, 'box-${Random().nextInt(1 << 32)}');
        expect(notifier.proceed(), isNull);
        if (lost) {
          app.network.loseNextAnswer('POST', '/client/orders');
          await notifier.place();
          form = app.container.read(provider) as OrderFormOpen;
          expect(form.placedOrderId, isNull);
          expect(form.refusal?.failure, isA<NetworkFailure>());
          expect(form.isSending, isFalse);
        }
        await notifier.place();
        form = app.container.read(provider) as OrderFormOpen;
        expect(form.refusal, isNull);

        final order = (await repository.merchantOrder(form.placedOrderId!)).order;
        expect(order.status, OrderStatus.completed);
        // Whatever code the stock held next, in the shape the staff helpers give them.
        expect(order.result.code, matches(r'^[A-Za-z0-9]+-\d+-\d{4}$'));
        final list = await repository.merchantOrders(const MerchantOrderFilter(), start: 0, limit: 25);
        expect(list.total, lost ? 2 : 1);
        app.container.invalidate(walletProvider);
        await app.waitFor(walletProvider, (wallet) => !wallet.isLoading);
        expect(await _wallet(app), balance - price);
        balance = balance - price;
      }
    });

    test('a merchant is refused for a changed price and for an empty wallet, and pays nothing', () async {
      final standard = ((await backend.staff('rankIds', const []))! as Map<String, dynamic>)['merchant'] as int;

      // Which other merchant rank lists a service at least a tenth cheaper than the one new merchants start in.
      final (scout, scoutAccount) = await merchant('0');
      Future<List<MerchantService>> prices(RealApp app) async =>
          (await app.container
                  .read(catalogRepositoryProvider)
                  .merchantServices(MerchantPriceQuery(), start: 0, limit: 50))
              .items;
      final usual = {for (final service in await prices(scout)) service.id: service.price};
      int? cheaperRank;
      int? id;
      for (final rank in [standard + 2, standard + 1]) {
        final row = (await backend.staff('changeRank', [scoutAccount.id, rank]))! as Map<String, dynamic>;
        if ((row['rank'] as Map<String, dynamic>)['kind'] != 'merchant') continue;
        for (final service in await prices(scout)) {
          final higher = usual[service.id];
          if (service.type == ServiceType.imei && higher != null && higher.units * 10 > service.price.units * 11) {
            (cheaperRank, id) = (rank, service.id);
          }
        }
        if (id != null) break;
      }
      expect(id, isNotNull, reason: 'no two merchant ranks are more than a tenth apart');
      expect(scout.session, isA<SignedIn>(), reason: 'a move between merchant ranks keeps the session');

      final account = await backend.newAccount(isMerchant: true);
      await backend.staff('creditAccount', [account.id, '20']);
      await backend.staff('changeRank', [account.id, cheaperRank]);
      final app = RealApp();
      await app.signIn(account);
      app.watch(walletProvider);
      final before = await _wallet(app);

      final provider = orderFormProvider(id!);
      app.watch(provider);
      var form = (await app.waitFor(provider, (state) => state is OrderFormOpen)) as OrderFormOpen;
      final old = form.draft.detail.service.price;
      final notifier = app.container.read(provider.notifier)..setField('imei', _imei());
      expect(notifier.proceed(), isNull);
      await backend.staff('changeRank', [account.id, standard]);
      await notifier.place();
      form = (await app.waitFor(
        provider,
        (state) => state is OrderFormOpen && !state.isSending && !state.isReloading,
      )) as OrderFormOpen;
      final refusal = form.refusal! as PriceChanged;
      expect((refusal.listed, refusal.current), (old, usual[id]));
      expect(failureText(refusal.failure), 'The price changed since you last saw it. Review the new price.');
      expect(form.placedOrderId, isNull);
      expect(form.draft.total, usual[id]);
      expect(await _wallet(app), before);
      final repository = app.container.read(ordersRepositoryProvider);
      expect((await repository.merchantOrders(const MerchantOrderFilter(), start: 0, limit: 25)).total, 0);
      await notifier.place();
      form = app.container.read(provider) as OrderFormOpen;
      expect(form.refusal, isNull);
      expect((await repository.merchantOrder(form.placedOrderId!)).order.totalPrice, usual[id]);

      // Not enough money.
      final expensive = await serviceId('IMEI-ICL-LOST');
      final (poor, _) = await merchant('1');
      final empty = orderFormProvider(expensive);
      poor.watch(empty);
      var refused =
          (await poor.waitFor(empty, (state) => state is OrderFormOpen && state.available != null)) as OrderFormOpen;
      expect(refused.isLowBalance, isTrue);
      final send = poor.container.read(empty.notifier)..setField('imei', _imei());
      expect(send.proceed(), isNull);
      await send.place();
      refused = poor.container.read(empty) as OrderFormOpen;
      expect(refused.refusal, isA<InsufficientFunds>());
      expect(failureText(refused.refusal!.failure), 'Your balance is too low for this order. Add funds and try again.');
      expect(await _wallet(poor), Money.parse('1', accountCurrency));
      poor.watch(merchantOrdersProvider);
      expect((await poor.loaded(merchantOrdersProvider)).items, isEmpty);
    });

    test('a merchant searches, filters, pages through and exports the order list', () async {
      final cheap = await serviceId('IMEI-BLK-CHK');
      final manual = await serviceId('IMEI-ICL-LOST');
      final (app, _) = await merchant('100');
      final repository = app.container.read(ordersRepositoryProvider);
      final imeis = [for (var i = 0; i < 26; i++) _imei()];
      await repository.place({'serviceId': cheap, 'imeis': imeis}, idempotencyKey: 'many-${imeis.first}');
      final (order: special, isReplay: _) = await repository.place({
        'serviceId': manual,
        'inputs': {'imei': _imei()},
      }, idempotencyKey: 'one-${imeis.first}');
      await repository.cancel(special.id);

      app.watch(merchantOrdersProvider);
      final first = await app.loaded(merchantOrdersProvider);
      expect((first.items.length, first.total, first.hasMore), (25, 27, true));
      expect(first.items.first.id, special.id);
      await app.container.read(merchantOrdersProvider.notifier).loadMore();
      final all = app.container.read(merchantOrdersProvider).requireValue;
      expect((all.items.length, all.hasMore, all.loadMoreFailure), (27, false, null));
      expect(all.items.map((order) => order.id).toSet(), hasLength(27));
      final one = all.items.firstWhere((order) => order.imei == imeis[3]);
      await backend.staff('completeOrder', [one.id, 'CLEAN-0001']);

      Future<List<int>> listed(MerchantOrderFilter filter) async {
        app.container.read(merchantOrderFilterProvider.notifier).apply(filter);
        final state = await app.waitFor(merchantOrdersProvider, (value) => !value.isLoading);
        return [for (final order in state.requireValue.items) order.id];
      }

      app.watch(merchantOrderFilterProvider);
      expect(await listed(MerchantOrderFilter(search: imeis[3])), [one.id]);
      expect(await listed(MerchantOrderFilter(search: '${special.id}')), contains(special.id));
      expect(await listed(MerchantOrderFilter(search: special.serviceName)), [special.id]);
      expect(await listed(const MerchantOrderFilter(statuses: {OrderStatus.completed})), [one.id]);
      expect(await listed(const MerchantOrderFilter(statuses: {OrderStatus.rejected})), [special.id]);
      expect(
        await listed(const MerchantOrderFilter(statuses: {OrderStatus.completed, OrderStatus.rejected})),
        unorderedEquals([one.id, special.id]),
      );
      expect(await listed(const MerchantOrderFilter(type: ServiceType.server)), isEmpty);
      expect((await listed(const MerchantOrderFilter(sort: OrderSort.totalDown))).first, special.id);
      expect((await listed(const MerchantOrderFilter(sort: OrderSort.oldest))).first, lessThan(special.id));

      String day(DateTime time) => time.toUtc().toIso8601String().substring(0, 10);
      final created = day(special.createdAt);
      final dayBefore = day(special.createdAt.subtract(const Duration(days: 1)));
      await listed(MerchantOrderFilter(from: created, to: created));
      expect(app.container.read(merchantOrdersProvider).requireValue.total, 27);
      expect(await listed(MerchantOrderFilter(to: dayBefore)), isEmpty);

      app.watch(orderExportProvider);
      Future<List<String>> exported(MerchantOrderFilter filter) async {
        app.container.read(merchantOrderFilterProvider.notifier).apply(filter);
        final file = await app.container.read(orderExportProvider.notifier).export();
        expect(app.container.read(orderExportProvider).failure, isNull);
        expect(file!.name, endsWith('.csv'));
        return const LineSplitter().convert(utf8.decode(file.bytes));
      }

      expect(await exported(const MerchantOrderFilter()), hasLength(28));
      final done = await exported(const MerchantOrderFilter(statuses: {OrderStatus.completed}));
      expect(done, hasLength(2));
      expect(done.last, contains(imeis[3]));
    });
  });
}

/// A valid IMEI nobody else has ordered.
String _imei() {
  final random = Random();
  final digits = [3, 5, for (var i = 0; i < 12; i++) random.nextInt(10)];
  var sum = 0;
  for (final (index, digit) in digits.indexed) {
    final weighted = index.isOdd ? digit * 2 : digit;
    sum += weighted > 9 ? weighted - 9 : weighted;
  }
  return '${digits.join()}${(10 - sum % 10) % 10}';
}

Future<Money> _wallet(RealApp app) async =>
    ((await app.waitFor(walletProvider, (wallet) => wallet.hasValue)).requireValue as MerchantWallet).available;

/// Waits for the open order to read its completion, which it does every 30 seconds.
Future<MerchantOrderDetail> _completed(RealApp app, ProviderListenable<AsyncValue<MerchantOrderDetail>> detail) async {
  final found = Completer<MerchantOrderDetail>();
  app.container.listen(detail, (_, value) {
    if (value.value case final order? when order.order.status == OrderStatus.completed && !found.isCompleted) {
      found.complete(order);
    }
  }, fireImmediately: true);
  return found.future.timeout(const Duration(seconds: 40));
}

/// Opens the live stream of the account, as the app's shell does.
Future<void> _online(RealApp app) async {
  app.watch(notificationFeedProvider);
  final connection = app.container.read(accountStreamProvider)!;
  if (connection.status != LiveStatus.open) {
    await connection.statusChanges.firstWhere((status) => status == LiveStatus.open);
  }
}
