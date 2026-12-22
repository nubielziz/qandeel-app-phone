import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/features/account/application/account_providers.dart';
import 'package:imei_hub/features/account/application/api_keys_controller.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:imei_hub/features/catalog/application/merchant_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/preferences_controllers.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

/// The rows of one list whose details are opened.
const _opened = 40;

/// The kinds of statement lines the app has a name of its own for.
const _retailKinds = {'deposit', 'b2c_payment', 'refund', 'adjustment', 'chargeback', 'wallet_transfer'};
const _merchantKinds = {
  'deposit',
  'withdrawal',
  'order_hold',
  'order_release',
  'commission',
  'adjustment',
  'refund',
  'fee',
  'wallet_transfer',
};

void main() {
  final accounts = [
    for (final pair in (Platform.environment['DEMO_ACCOUNTS'] ?? '').split(','))
      if (pair.contains(':'))
        (email: pair.substring(0, pair.indexOf(':')).trim(), password: pair.substring(pair.indexOf(':') + 1).trim()),
  ];
  final skip = LocalBackend.skip != false
      ? LocalBackend.skip
      : accounts.isEmpty
      ? 'needs DEMO_ACCOUNTS ("email:password,…") of demo accounts with a history'
      : false;

  group('against the local backend', skip: skip, () {
    if (accounts.isEmpty) test('reads everything an account can see', () {});

    // Named by their place in the list: no address shows in a report. Nothing here changes what the account holds.
    for (final (index, account) in accounts.indexed) {
      test('reads everything an account can see: account ${index + 1}', () async {
        final app = RealApp();
        await app.signIn((id: 0, email: account.email, password: account.password, isMerchant: false));
        final profile = app.container.read(accountProvider)!;
        final reading = _Reading(app, profile);

        await reading.section('profile', reading.profileValues);
        if (profile.family.isMerchant) {
          await reading.section('orders', reading.merchantOrders);
          await reading.section('invoices', reading.invoices);
          await reading.section('price list', reading.priceList);
          await reading.section('API keys', reading.apiKeys);
          await reading.section('email preferences', reading.preferences);
        } else {
          await reading.section('orders', reading.retailOrders);
          await reading.section('top-ups', reading.topUps);
        }
        await reading.section('wallet and statement', reading.walletAndStatement);
        await reading.section('payment methods', reading.paymentMethods);
        await reading.section('tickets', reading.tickets);
        await reading.section('notifications', reading.notifications);
        await reading.section('Telegram', reading.telegram);

        expect(reading.problems, isEmpty, reason: '${profile.family.name} account ${index + 1}');
      }, timeout: const Timeout(Duration(seconds: 90)));
    }
  });
}

/// Reads one account through the controllers of the screens and notes what does not add up. A note names rows by their id
/// only, never anything that belongs to a person.
final class _Reading {
  _Reading(this.app, this.account);

  final RealApp app;
  final AccountProfile account;
  final List<String> problems = [];
  String _section = '';

  ProviderContainer get _container => app.container;

  void check(bool holds, String what) {
    if (!holds) problems.add('$_section: $what');
  }

  /// A section that cannot be read is a problem of its own and does not hide the ones after it.
  Future<void> section(String name, Future<void> Function() read) async {
    _section = name;
    try {
      await read();
    } on Failure catch (failure) {
      final detail = switch (failure) {
        ApiFailure(:final status, :final code) => '$status $code',
        _ => '${failure.runtimeType}',
      };
      problems.add('$name: not read ($detail)');
    } on TimeoutException catch (timeout) {
      problems.add('$name: ${timeout.message}');
    }
  }

  /// Watches [provider] only until it has a value that passes [done], as a screen that is opened and closed again.
  Future<T> _settled<T>(ProviderListenable<T> provider, bool Function(T value) done) async {
    final found = Completer<T>();
    final subscription = _container.listen(provider, (_, value) {
      if (!found.isCompleted && done(value)) found.complete(value);
    }, fireImmediately: true);
    try {
      return await found.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException('a ${T.toString()} never arrived'),
      );
    } finally {
      subscription.close();
    }
  }

  Future<T> _value<T>(ProviderListenable<AsyncValue<T>> provider) async {
    final value = await _settled(provider, (value) => !value.isLoading);
    if (value.error case final Failure failure) throw failure;
    return value.requireValue;
  }

  /// Every page of a list, as a person who scrolls to its end sees it.
  Future<List<T>> _all<T>(
    String what,
    ProviderListenable<AsyncValue<PagedState<T>>> provider,
    PagedNotifier<T> Function() notifier,
    Object Function(T row) id,
  ) async {
    final subscription = _container.listen(provider, (_, _) {});
    try {
      var list = await _value(provider);
      final total = list.total;
      while (list.hasMore) {
        final before = list.nextStart;
        await notifier().loadMore();
        list = subscription.read().requireValue;
        if (list.loadMoreFailure case final failure?) throw failure;
        if (list.nextStart <= before) break;
      }
      check(!list.hasMore, '$what stops before its end');
      check(list.items.map(id).toSet().length == list.items.length, '$what shows a row twice');
      check(list.items.length == total, '$what says $total rows and shows ${list.items.length}');
      return list.items;
    } finally {
      subscription.close();
    }
  }

  bool _isPast(DateTime moment) =>
      moment.isAfter(DateTime.utc(2015)) && moment.isBefore(DateTime.now().toUtc().add(const Duration(minutes: 5)));

  bool _isSorted<T extends Object>(Iterable<Comparable<T>> values, {required bool ascending}) {
    final list = values.toList();
    for (var i = 1; i < list.length; i++) {
      final order = list[i - 1].compareTo(list[i] as T);
      if (ascending ? order > 0 : order < 0) return false;
    }
    return true;
  }

  Future<void> _file(Future<DownloadedFile?> Function() download, Failure? Function() failure, String what) async {
    final file = await download();
    if (file == null) {
      if (failure() case final Failure refused) throw refused;
      check(false, '$what gave no file and no reason');
      return;
    }
    check(file.bytes.isNotEmpty, '$what is empty');
  }

  Future<void> _stored(int fileId, String what) async {
    final subscription = _container.listen(fileDownloadProvider(fileId), (_, _) {});
    try {
      await _file(
        () => _container.read(fileDownloadProvider(fileId).notifier).download(),
        () => subscription.read().failure,
        what,
      );
    } finally {
      subscription.close();
    }
  }

  /// The records of a CSV file, its header left out. A line break inside quotes belongs to its record.
  int _csvRows(DownloadedFile file) {
    var quoted = false;
    var records = 0;
    var open = false;
    for (final unit in utf8.decode(file.bytes).codeUnits) {
      if (unit == 0x22) quoted = !quoted;
      if (unit == 0x0A && !quoted) {
        if (open) records++;
        open = false;
      } else if (unit != 0x0D) {
        open = true;
      }
    }
    return records + (open ? 1 : 0) - 1;
  }

  Future<void> profileValues() async {
    check(account.status != AccountStatus.unknown, 'an account status the app does not know');
    check(_isPast(account.createdAt), 'the account was made at ${account.createdAt}');
  }

  // ---- A merchant's orders ----

  Future<List<MerchantOrder>> _orders(MerchantOrderFilter filter, String what) async {
    final subscription = _container.listen(merchantOrderFilterProvider, (_, _) {});
    try {
      _container.read(merchantOrderFilterProvider.notifier).apply(filter);
      return await _all(
        what,
        merchantOrdersProvider,
        () => _container.read(merchantOrdersProvider.notifier),
        (row) => row.id,
      );
    } finally {
      subscription.close();
    }
  }

  void _checkOrder(MerchantOrder order) {
    final id = 'order ${order.id}';
    check(order.status != OrderStatus.unknown, '$id has an unknown status');
    check(order.serviceType != ServiceType.unknown, '$id has an unknown service type');
    check(order.source != OrderSource.unknown, '$id has an unknown source');
    check(order.verificationStatus != VerificationStatus.unknown, '$id has an unknown verification status');
    check(order.cancelBlocked != CancelBlock.unknown, '$id has an unknown reason against cancelling');
    check(order.verifyBlocked != VerifyBlock.unknown, '$id has an unknown reason against verification');
    check(order.quantity > 0, '$id has the quantity ${order.quantity}');
    check(!order.totalPrice.isNegative && !order.unitPrice.isNegative, '$id has a negative price');
    check(_isPast(order.createdAt), '$id was made at ${order.createdAt}');
    check(order.completedAt?.isBefore(order.createdAt) != true, '$id was completed before it was made');
  }

  Future<void> merchantOrders() async {
    final all = await _orders(const MerchantOrderFilter(), 'the list of orders');
    all.forEach(_checkOrder);
    check(_isSorted(all.map((o) => o.createdAt), ascending: false), 'the newest orders are not first');
    final ids = {for (final order in all) order.id};

    var byStatus = 0;
    final counted = <OrderStatus, int>{};
    for (final status in OrderStatus.values.where((s) => s != OrderStatus.unknown)) {
      final rows = await _orders(MerchantOrderFilter(statuses: {status}), 'the ${status.name} orders');
      check(rows.every((o) => o.status == status), 'the ${status.name} filter shows other orders');
      counted[status] = rows.length;
      byStatus += rows.length;
    }
    check(byStatus == all.length, 'the statuses add up to $byStatus of ${all.length} orders');

    var byType = 0;
    for (final type in ServiceType.values.where((t) => t != ServiceType.unknown)) {
      final rows = await _orders(MerchantOrderFilter(type: type), 'the ${type.name} orders');
      check(rows.every((o) => o.serviceType == type), 'the ${type.name} filter shows other orders');
      byType += rows.length;
    }
    check(byType == all.length, 'the types add up to $byType of ${all.length} orders');

    for (final sort in OrderSort.values.where((s) => s != OrderSort.newest)) {
      final rows = await _orders(MerchantOrderFilter(sort: sort), 'the orders sorted ${sort.name}');
      check(rows.map((o) => o.id).toSet().containsAll(ids), 'the order ${sort.name} loses rows');
      check(switch (sort) {
        OrderSort.newest || OrderSort.oldest => _isSorted(rows.map((o) => o.createdAt), ascending: true),
        OrderSort.totalUp => _isSorted(rows.map((o) => o.totalPrice), ascending: true),
        OrderSort.totalDown => _isSorted(rows.map((o) => o.totalPrice), ascending: false),
      }, 'the order ${sort.name} is not kept');
    }

    if (all.where((o) => o.imei != null).firstOrNull case final order?) {
      final found = await _orders(MerchantOrderFilter(search: order.imei!), 'a search for an IMEI');
      check(found.any((o) => o.id == order.id), 'the search for its IMEI does not find order ${order.id}');
    }
    if (all.firstOrNull case final order?) {
      final day = order.createdAt.toIso8601String().substring(0, 10);
      final rows = await _orders(MerchantOrderFilter(from: day, to: day), 'the orders of one day');
      final sameDay = all.where((o) => o.createdAt.toIso8601String().startsWith(day)).length;
      check(rows.length == sameDay, 'the day $day shows ${rows.length} of its $sameDay orders');
    }

    await _merchantOrderDetails(all);
    await _dashboard(all, counted);
    await _orderExport(all.length);
  }

  Future<void> _merchantOrderDetails(List<MerchantOrder> all) async {
    for (final row in all.take(_opened)) {
      final detail = await _value(merchantOrderProvider(row.id));
      final order = detail.order;
      _checkOrder(order);
      check(
        order.id == row.id && order.status == row.status && order.totalPrice == row.totalPrice,
        'order ${row.id} differs between the list and its page',
      );
      for (final event in detail.events) {
        check(event.type != OrderEventType.unknown, 'order ${row.id} has an unknown event');
        check(_isPast(event.createdAt), 'an event of order ${row.id} is dated ${event.createdAt}');
      }
      if (order.result.fileId case final fileId?) await _stored(fileId, 'the result file of order ${row.id}');
      if (order.inputFileId case final fileId?) await _stored(fileId, 'the input file of order ${row.id}');
    }
  }

  Future<void> _dashboard(List<MerchantOrder> all, Map<OrderStatus, int> counted) async {
    final dashboard = await _value(orderDashboardProvider);
    final counts = dashboard.counts;
    check(
      counts.pending == counted[OrderStatus.pending] &&
          counts.processing == counted[OrderStatus.processing] &&
          counts.completed == counted[OrderStatus.completed] &&
          counts.rejected == counted[OrderStatus.rejected],
      'the dashboard counts differ from the filtered lists',
    );
    check(counts.total == all.length, 'the dashboard counts ${counts.total} orders, the list ${all.length}');
    check(dashboard.openOrders == counts.pending + counts.processing, 'the dashboard open orders do not add up');
    final latest = [for (final order in dashboard.latestOrders) order.id];
    check(
      '$latest' == '${[for (final order in all.take(latest.length)) order.id]}',
      'the latest orders of the dashboard are not the first of the list',
    );
    check(dashboard.wallet == await _value(walletProvider), 'the dashboard wallet differs from the wallet');
  }

  Future<void> _orderExport(int total) async {
    final subscriptions = [
      _container.listen(merchantOrderFilterProvider, (_, _) {}),
      _container.listen(orderExportProvider, (_, _) {}),
    ];
    try {
      _container.read(merchantOrderFilterProvider.notifier).apply(const MerchantOrderFilter());
      final file = await _container.read(orderExportProvider.notifier).export();
      if (file == null) throw _container.read(orderExportProvider).failure!;
      check(_csvRows(file) == total, 'the CSV file has ${_csvRows(file)} of $total orders');
    } finally {
      for (final subscription in subscriptions) {
        subscription.close();
      }
    }
  }

  // ---- A customer's orders ----

  Future<List<RetailOrder>> _retail(Set<OrderStatus> statuses, String what) async {
    final subscription = _container.listen(retailOrderStatusesProvider, (_, _) {});
    try {
      _container.read(retailOrderStatusesProvider.notifier).choose(statuses);
      return await _all(what, retailOrdersProvider, () => _container.read(retailOrdersProvider.notifier), (o) => o.id);
    } finally {
      subscription.close();
    }
  }

  Future<void> retailOrders() async {
    final all = await _retail(const {}, 'the list of orders');
    check(_isSorted(all.map((o) => o.createdAt), ascending: false), 'the newest orders are not first');
    var byStatus = 0;
    for (final status in OrderStatus.values.where((s) => s != OrderStatus.unknown)) {
      final rows = await _retail({status}, 'the ${status.name} orders');
      check(rows.every((o) => o.status == status), 'the ${status.name} filter shows other orders');
      byStatus += rows.length;
    }
    check(byStatus == all.length, 'the statuses add up to $byStatus of ${all.length} orders');

    for (final row in all.take(_opened)) {
      final id = 'order ${row.id}';
      check(row.status != OrderStatus.unknown, '$id has an unknown status');
      check(row.quantity > 0 && !row.totalPrice.isNegative && !row.taxAmount.isNegative, '$id has a wrong amount');
      check(_isPast(row.createdAt), '$id was made at ${row.createdAt}');
      final token = row.trackingToken;
      if (token == null) continue;
      final order = await _value(trackedOrderProvider(token));
      if (order == null) {
        check(false, '$id has a tracking token that opens nothing');
        continue;
      }
      check(order.status == row.status && order.serviceName == row.serviceName, '$id differs on its tracking page');
      check(order.serviceType != ServiceType.unknown, '$id has an unknown service type');
      check(order.timeline.every((e) => e.type != TimelineType.unknown), '$id has an unknown step');
      check(order.timeline.every((e) => _isPast(e.createdAt)), '$id has a step with a wrong date');
      await _receipt(token, id);
    }
  }

  Future<void> _receipt(String token, String order) async {
    final subscription = _container.listen(receiptProvider(token), (_, _) {});
    try {
      final file = await _container.read(receiptProvider(token).notifier).download();
      if (file != null) {
        check(file.bytes.isNotEmpty, 'the receipt of $order is empty');
      } else if (subscription.read().failure case final Failure failure
          // An order without a receipt says so; anything else is a failure of the read.
          when failure is! ApiFailure || failure.code != 'NOT_FOUND') {
        throw failure;
      }
    } finally {
      subscription.close();
    }
  }

  // ---- Money ----

  Future<void> walletAndStatement() async {
    final wallet = await _value(walletProvider);
    check(wallet.available <= wallet.balance + wallet.creditLimit, 'more is available than balance and credit');
    check(!wallet.reserved.isNegative, 'a negative amount is held');

    final range = _container.listen(statementRangeProvider, (_, _) {});
    try {
      Future<List<StatementLine>> lines(String what) =>
          _all(what, statementProvider, () => _container.read(statementProvider.notifier), (line) => line.id);
      final all = await lines('the statement');
      final kinds = account.family.isMerchant ? _merchantKinds : _retailKinds;
      for (final line in all) {
        check(kinds.contains(line.kind), 'line ${line.id} has the unknown kind ${line.kind}');
        check(_isPast(line.createdAt), 'line ${line.id} is dated ${line.createdAt}');
      }
      check(_isSorted(all.map((l) => l.createdAt), ascending: false), 'the newest lines are not first');
      for (var i = 0; i + 1 < all.length; i++) {
        check(
          all[i + 1].balanceAfter + all[i].amount == all[i].balanceAfter,
          'the running balance breaks at line ${all[i].id}',
        );
      }
      if (all.isEmpty) {
        check(wallet.balance.isZero, 'a balance of ${wallet.balance} without any line');
      } else {
        check(
          all.first.balanceAfter == wallet.balance,
          'the statement ends at ${all.first.balanceAfter}, the wallet says ${wallet.balance}',
        );
        check(all.last.balanceAfter == all.last.amount, 'the first line of the statement does not start at zero');
      }

      if (!account.family.isMerchant && all.isNotEmpty) {
        final day = all.first.createdAt.toIso8601String().substring(0, 10);
        check(_container.read(statementRangeProvider.notifier).choose(from: day, to: day) == null, 'no range');
        final narrowed = await lines('the statement of one day');
        final sameDay = all.where((l) => l.createdAt.toIso8601String().startsWith(day)).length;
        check(narrowed.length == sameDay, 'the day $day shows ${narrowed.length} of its $sameDay lines');
      }
      if (account.family.isMerchant) await _statementExport(all.length);
    } finally {
      range.close();
    }
  }

  Future<void> _statementExport(int total) async {
    final subscription = _container.listen(statementExportProvider, (_, _) {});
    try {
      final file = await _container.read(statementExportProvider.notifier).export();
      if (file == null) throw subscription.read().failure!;
      check(_csvRows(file) == total, 'the CSV file has ${_csvRows(file)} of $total lines');
    } finally {
      subscription.close();
    }
  }

  Future<void> paymentMethods() async {
    for (final method in await _value(paymentMethodsProvider)) {
      check(method.kind != MethodKind.unknown, 'method ${method.id} has an unknown kind');
      check(method.type != MethodType.unknown, 'method ${method.id} has an unknown type');
      check(!method.minAmount.isNegative && !method.feeFixed.isNegative, 'method ${method.id} has a negative amount');
    }
  }

  void _checkTopUp(TopUp topUp) {
    final id = 'top-up ${topUp.id}';
    check(topUp.status != TopUpStatus.unknown, '$id has an unknown status');
    check(topUp.method.kind != MethodKind.unknown, '$id has a method of an unknown kind');
    check(topUp.method.type != MethodType.unknown, '$id has a method of an unknown type');
    check(topUp.amount.isPositive && !topUp.fee.isNegative, '$id has a wrong amount');
    check(topUp.netAmount + topUp.fee == topUp.amount, '$id: net and fee are not the amount');
    check(_isPast(topUp.createdAt), '$id was made at ${topUp.createdAt}');
  }

  Future<void> topUps() async {
    final all = await _all('the list of top-ups', topUpsProvider, () => _container.read(topUpsProvider.notifier), (t) {
      return t.id;
    });
    final latest = await _value(latestTopUpsProvider);
    check(
      '${[for (final t in latest) t.id]}' == '${[for (final t in all.take(10)) t.id]}',
      'the latest top-ups are not the first of the list',
    );
    for (final row in all.take(_opened)) {
      _checkTopUp(row);
      final detail = await _value(topUpProvider(row.id));
      _checkTopUp(detail);
      check(detail.status == row.status && detail.amount == row.amount, 'top-up ${row.id} differs on its page');
    }
    final wallet = await _value(walletProvider) as RetailWallet;
    final waiting = all.where((t) => t.status == TopUpStatus.awaitingPayment || t.status == TopUpStatus.inReview);
    check(
      wallet.pendingTopUps.count == waiting.length,
      'the wallet counts ${wallet.pendingTopUps.count} pending top-ups, the list ${waiting.length}',
    );
    final sum = waiting.fold(const Money.zero(accountCurrency), (sum, t) => sum + t.amount);
    check(wallet.pendingTopUps.amount == sum, 'the pending amount is ${wallet.pendingTopUps.amount}, the list $sum');
  }

  Future<List<Invoice>> _invoices(InvoiceFilter filter, String what) async {
    final subscription = _container.listen(invoiceFilterProvider, (_, _) {});
    try {
      _container.read(invoiceFilterProvider.notifier).choose(filter);
      return await _all(what, invoicesProvider, () => _container.read(invoicesProvider.notifier), (i) => i.id);
    } finally {
      subscription.close();
    }
  }

  Future<void> invoices() async {
    final all = await _invoices(const InvoiceFilter(), 'the list of invoices');
    final counts = await _value(invoiceCountsProvider);
    for (final status in InvoiceStatus.values.where((s) => s != InvoiceStatus.unknown)) {
      final rows = await _invoices(InvoiceFilter(status: status), 'the ${status.name} invoices');
      check(rows.every((i) => i.status == status), 'the ${status.name} filter shows other invoices');
      final counted = switch (status) {
        InvoiceStatus.open => counts.open,
        InvoiceStatus.paid => counts.paid,
        _ => counts.voided,
      };
      check(counted == rows.length, 'the tab ${status.name} counts $counted, its list has ${rows.length}');
    }
    for (final kind in [InvoiceKind.topup, InvoiceKind.manual]) {
      final rows = await _invoices(InvoiceFilter(kind: kind), 'the ${kind.name} invoices');
      final expected = all.where((i) => i.kind == kind).length;
      check(rows.length == expected, 'the ${kind.name} filter shows ${rows.length} of $expected');
    }
    for (final sort in InvoiceSort.values.where((s) => s != InvoiceSort.newest)) {
      final rows = await _invoices(InvoiceFilter(sort: sort), 'the invoices sorted ${sort.name}');
      check(rows.length == all.length, 'the order ${sort.name} loses rows');
      check(switch (sort) {
        InvoiceSort.newest || InvoiceSort.oldest => _isSorted(rows.map((i) => i.createdAt), ascending: true),
        InvoiceSort.totalUp => _isSorted(rows.map((i) => i.total), ascending: true),
        InvoiceSort.totalDown => _isSorted(rows.map((i) => i.total), ascending: false),
      }, 'the order ${sort.name} is not kept');
    }
    if (all.firstOrNull case final invoice?) {
      final found = await _invoices(InvoiceFilter(search: invoice.number), 'a search for a number');
      check(found.any((i) => i.id == invoice.id), 'the search for its number does not find invoice ${invoice.id}');
    }

    for (final row in all.take(_opened)) {
      final detail = await _value(invoiceProvider(row.id));
      final invoice = detail.invoice;
      final id = 'invoice ${row.id}';
      check(invoice.status != InvoiceStatus.unknown, '$id has an unknown status');
      check(invoice.kind != InvoiceKind.unknown, '$id has an unknown kind');
      check(invoice.status == row.status && invoice.total == row.total, '$id differs on its page');
      check(!invoice.total.isNegative && _isPast(invoice.createdAt), '$id has a wrong total or date');
      for (final payment in detail.payments) {
        check(payment.status != PaymentStatus.unknown, '$id has a payment of an unknown status');
        check(payment.methodType != MethodType.unknown, '$id has a payment of an unknown method');
        if (payment.receiptFileId case final fileId?) await _stored(fileId, 'the receipt of $id');
      }
      if (invoice.pdfFileId case final fileId?) await _stored(fileId, 'the document of $id');
    }
  }

  // ---- A merchant's catalog and settings ----

  Future<List<MerchantService>> _prices(MerchantPriceQuery query, String what) => _all(
    what,
    merchantPriceListProvider(query),
    () => _container.read(merchantPriceListProvider(query).notifier),
    (service) => service.id,
  );

  Future<void> priceList() async {
    final all = await _prices(MerchantPriceQuery(), 'the price list');
    check(all.isNotEmpty, 'the price list is empty');
    var byType = 0;
    for (final type in ServiceType.values.where((t) => t != ServiceType.unknown)) {
      final rows = await _prices(MerchantPriceQuery(type: type), 'the ${type.name} prices');
      check(rows.every((s) => s.type == type), 'the ${type.name} filter shows other services');
      byType += rows.length;
    }
    check(byType == all.length, 'the types add up to $byType of ${all.length} services');
    for (final sort in [PriceListSort.name, PriceListSort.type]) {
      final rows = await _prices(MerchantPriceQuery(sort: sort), 'the prices sorted ${sort.name}');
      check(rows.length == all.length, 'the order ${sort.name} loses rows');
    }

    final shown = all.take(_opened).toList();
    final watched = [for (final service in shown) _container.listen(ownPriceProvider(service.id), (_, _) {})];
    try {
      for (final (index, service) in shown.indexed) {
        check(service.type != ServiceType.unknown, 'service ${service.id} has an unknown type');
        check(!service.price.isNegative, 'service ${service.id} has a negative price');
        final own = await _settled(ownPriceProvider(service.id), (price) => price is! PendingPrice);
        check(
          own is OwnPrice && own.price == service.price,
          'service ${service.id}: its own price is not the one of the list (${own.runtimeType})',
        );
        watched[index].close();

        final form = await _settled(orderFormProvider(service.id), (form) => form is! OrderFormLoading);
        if (form is! OrderFormOpen) {
          check(false, 'the order form of service ${service.id} does not open (${form.runtimeType})');
          continue;
        }
        check(form.draft.detail.service.price == service.price, 'service ${service.id} has another price in its form');
        check(
          form.draft.detail.fields.every((field) => field.type != OrderFieldType.unknown),
          'service ${service.id} has a field of an unknown type',
        );
        check(
          form.draft.detail.references.every((r) => r.list != ServiceReferenceList.unknown),
          'service ${service.id} has a reference of an unknown list',
        );
      }
    } finally {
      for (final subscription in watched) {
        subscription.close();
      }
    }

    final export = _container.listen(priceExportProvider, (_, _) {});
    try {
      final file = await _container.read(priceExportProvider.notifier).export(MerchantPriceQuery());
      if (file == null) throw export.read().failure!;
      check(_csvRows(file) == all.length, 'the CSV file has ${_csvRows(file)} of ${all.length} services');
    } finally {
      export.close();
    }
  }

  Future<void> apiKeys() async {
    final keys = await _all('the list of API keys', apiKeysProvider, () => _container.read(apiKeysProvider.notifier), (
      key,
    ) {
      return key.id;
    });
    for (final key in keys) {
      check(_isPast(key.createdAt) && key.rateLimitPerMin >= 0, 'API key ${key.id} has a wrong date or limit');
    }
  }

  Future<void> preferences() async {
    final preferences = await _value(notificationPreferencesProvider);
    check(preferences.events.isNotEmpty, 'no event can be switched');
  }

  /// The card shows nothing while the shop has no bot, which is not the same as a status that could not be read.
  Future<void> telegram() async {
    final status = await _container.read(accountRepositoryProvider(account.family)).telegramStatus();
    final state = await _value(telegramProvider);
    check((state is TelegramUnavailable) == !status.available, 'the Telegram card and the status of the API differ');
  }

  // ---- Tickets and notifications ----

  Future<void> tickets() async {
    final filter = _container.listen(ticketStatusFilterProvider, (_, _) {});
    try {
      Future<List<TicketRow>> list(Set<TicketStatus> statuses, String what) {
        _container.read(ticketStatusFilterProvider.notifier).show(statuses);
        return _all(what, ticketListProvider, () => _container.read(ticketListProvider.notifier), (row) => row.number);
      }

      final all = await list(const {}, 'the list of tickets');
      var byStatus = 0;
      for (final status in TicketStatus.values.where((s) => s != TicketStatus.unknown)) {
        final rows = await list({status}, 'the ${status.name} tickets');
        check(rows.every((row) => row.status == status), 'the ${status.name} filter shows other tickets');
        byStatus += rows.length;
      }
      check(byStatus == all.length, 'the statuses add up to $byStatus of ${all.length} tickets');

      if (all.any((row) => row.hasUnread)) {
        await _settled(unreadTicketsProvider, (dot) => dot);
      }
      for (final row in all.take(_opened)) {
        await _conversation(row);
      }
    } finally {
      filter.close();
    }
  }

  Future<void> _conversation(TicketRow row) async {
    final id = 'ticket ${row.number}';
    final subscription = _container.listen(conversationProvider(row.access), (_, _) {});
    try {
      final state = await _settled(conversationProvider(row.access), (state) => state is! ConversationLoading);
      if (state is! ConversationReady) {
        check(false, '$id does not open (${state.runtimeType})');
        return;
      }
      final TicketChat(:ticket, :conversation) = state.chat;
      check(ticket.number == row.number && conversation.status == row.status, '$id differs from its row');
      check(row.status != TicketStatus.unknown && row.category != TicketCategory.unknown, '$id has an unknown word');
      check(ticket.category == row.category, '$id has two categories');
      check(conversation.messages.isNotEmpty, '$id has no message');
      if (conversation.messages.lastOrNull case final last? when row.lastMessageFrom != null) {
        check(last.from == row.lastMessageFrom && last.createdAt == row.lastMessageAt, '$id: the last message differs');
      }
      for (final message in conversation.messages) {
        check(message.from != MessageSender.unknown, '$id has a message of an unknown sender');
        check(_isPast(message.createdAt), '$id has a message dated ${message.createdAt}');
        for (final file in message.attachments) {
          final provider = ticketFileProvider((access: row.access, file: file));
          final download = _container.listen(provider, (_, _) {});
          try {
            await _file(
              () => _container.read(provider.notifier).download(),
              () => download.read().failure,
              'a file of $id',
            );
          } finally {
            download.close();
          }
        }
      }
    } finally {
      subscription.close();
    }
  }

  Future<void> notifications() async {
    final count = _container.listen(unreadCountProvider, (_, _) {});
    try {
      Future<List<NotificationItem>> list(NotificationView view) => _all(
        'the ${view.name} notifications',
        notificationListProvider(view),
        () => _container.read(notificationListProvider(view).notifier),
        (item) => item.id,
      );
      final all = await list(NotificationView.all);
      final unread = await list(NotificationView.unread);
      for (final item in all) {
        final id = 'notification ${item.id}';
        check(item.category != NotificationCategory.unknown, '$id has an unknown category');
        check(item.title.isNotEmpty && _isPast(item.createdAt), '$id has no title or a wrong date');
        check(
          item.link == null || _container.read(appLinksProvider).fromPath(item.link) != null,
          '$id has a link that leads nowhere',
        );
      }
      final expected = {for (final item in all.where((item) => item.isUnread)) item.id};
      final listed = {for (final item in unread) item.id};
      check(
        listed.length == expected.length && listed.containsAll(expected),
        'the unread view holds ${listed.length} items, the list has ${expected.length} unread ones',
      );
      final badge = await _settled(unreadCountProvider, (value) => value != null);
      check(badge == unread.length.clamp(0, 100), 'the badge says $badge, the unread list has ${unread.length}');
    } finally {
      count.close();
    }
  }
}
