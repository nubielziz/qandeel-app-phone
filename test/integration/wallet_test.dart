import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/invoices/domain/invoice_rules.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/wallet/application/return_check_controller.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/domain/top_up_refusal.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/domain/wallet_rules.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

void main() {
  late final backend = LocalBackend.instance;

  group('against the local backend', skip: LocalBackend.skip, () {
    test('a customer adds funds by bank transfer, staff approve one and reject another', () async {
      final account = await _newAccount(backend);
      final app = RealApp();
      await app.signIn(account);
      app.watch(notificationFeedProvider);

      final wallet = await app.loaded(walletProvider) as RetailWallet;
      expect((wallet.balance, wallet.isEnabled, wallet.frozenAt), (_usd('0'), true, null));
      expect(wallet.pendingTopUps.count, 0);

      final methods = await app.loaded(paymentMethodsProvider);
      expect(wallet.hasCardTopUps, isFalse);
      expect(methods.map((method) => method.kind), everyElement(MethodKind.manual));
      final method = methods.firstWhere((method) => method.code == 'cliq-e2e');
      expect((method.minAmount, method.maxAmount), (_usd('5'), _usd('500')));
      expect(method.instructions, isNotEmpty);

      final form = app.hold(topUpFormProvider, topUpFormProvider.notifier);
      Future<List<String>> refusal(RetailWallet wallet, PaymentMethod method, String amount) async {
        expect(await form.send(wallet: wallet, method: method, amount: amount), isNull);
        final failure = app.container.read(topUpFormProvider).failure!;
        return [
          for (final refusal in topUpRefusals(failure, TopUpAction.create, method: method, limits: wallet.limits))
            refusal.text,
        ];
      }

      expect(await refusal(wallet, method, '2'), [r'The smallest top-up is $5.00.']);
      expect(app.container.read(topUpFormProvider).failure, isA<ValidationFailure>());
      // The screen may hold limits that are older than the shop's: then the API refuses, and its field has to be read.
      final stale = wallet.copyWith(limits: wallet.limits.copyWith(minTopUp: _usd('0')));
      expect(await refusal(stale, method.copyWith(minAmount: _usd('0')), '2'), [isNot(isEmpty)]);
      expect(app.container.read(topUpFormProvider).failure, isA<ApiFailure>());

      Future<TopUp> create(String amount) async {
        final started = await form.send(wallet: wallet, method: method, amount: amount);
        expect(app.container.read(topUpFormProvider).failure, isNull);
        expect(started, isA<TopUpCreated>());
        return started!.topUp;
      }

      final slot = fileUploadProvider((name: 'receipt', use: FileUse.document));
      app.watch(slot);
      Future<int> upload(String name, String mimeType, Uint8List bytes) async {
        final uploads = app.container.read(slot.notifier)..remove();
        await uploads.upload(UploadFile(name: name, mimeType: mimeType, bytes: bytes));
        final state = app.container.read(slot);
        expect(state, isA<UploadDone>(), reason: '$state');
        return (state as UploadDone).file.id;
      }

      final first = await create('25');
      expect((first.status, first.awaitsReceipt), (TopUpStatus.awaitingPayment, true));
      expect((first.amount, first.fee, first.netAmount), (_usd('25'), _usd('0'), _usd('25')));
      expect(first.instructionsToShow, method.instructions);

      final latest = await app.loaded(latestTopUpsProvider);
      expect(latest.single.id, first.id);
      app.watch(topUpProvider(first.id));
      expect((await app.loaded(topUpProvider(first.id))).instructionsToShow, method.instructions);

      // The API stores a reference without its separators, so the test sends one that has none.
      final reference = 'REF${first.id}';
      final picture = _png();
      final receipt = app.hold(topUpReceiptProvider(first.id), topUpReceiptProvider(first.id).notifier);
      final sent = await receipt.send(fileId: await upload('receipt.png', 'image/png', picture), reference: reference);
      expect(app.container.read(topUpReceiptProvider(first.id)).failure, isNull);
      expect((sent!.status, sent.hasReceipt, sent.reference), (TopUpStatus.inReview, true, reference));
      expect(app.container.read(topUpProvider(first.id)).requireValue.status, TopUpStatus.inReview);
      await app.waitFor(latestTopUpsProvider, (list) => list.value?.single.status == TopUpStatus.inReview);
      await app.waitFor(walletProvider, (value) {
        return switch (value.value) {
          final RetailWallet now => now.pendingTopUps.count == 1 && now.pendingTopUps.amount == _usd('25'),
          _ => false,
        };
      });

      await backend.staff('approveTopUp', [account.id, first.id]);
      // A customer is told nothing live about a credit: this is the pull to refresh of the screens.
      await app.container.read(walletProvider.notifier).refresh();
      await app.container.read(topUpProvider(first.id).notifier).refresh();
      final credited = app.container.read(walletProvider).requireValue as RetailWallet;
      expect((credited.balance, credited.available, credited.pendingTopUps.count), (_usd('25'), _usd('25'), 0));
      expect(credited.balance, await _staffBalance(backend, account.id));
      final arrived = app.container.read(topUpProvider(first.id)).requireValue;
      expect((arrived.status, arrived.instructionsToShow), (TopUpStatus.credited, null));
      expect(arrived.creditedAt, isNotNull);
      app.watch(statementProvider);
      final line = (await app.loaded(statementProvider)).items.single;
      expect((line.kind, line.amount, line.balanceAfter, line.memo), ('deposit', _usd('25'), _usd('25'), null));
      expect(statementKindName(AccountFamily.store, line.kind), 'Top-up');

      // The way back from a payment page reads the same top-up.
      app.watch(returnCheckProvider(first.id));
      final check = await app.waitFor(returnCheckProvider(first.id), (check) => check.isOver);
      expect(check, isA<PaymentCredited>().having((c) => c.arrived, 'arrived', _usd('25')));

      final second = await create('40.5');
      app.watch(topUpProvider(second.id));
      final secondReceipt = app.hold(topUpReceiptProvider(second.id), topUpReceiptProvider(second.id).notifier);
      // The receipt of the approved transfer cannot pay a second one, also as a new upload of the same bytes.
      final copy = await upload('receipt.png', 'image/png', picture);
      expect(await secondReceipt.send(fileId: copy), isNull);
      final used = app.container.read(topUpReceiptProvider(second.id)).failure!;
      expect(topUpRefusals(used, TopUpAction.receipt).single.field, 'fileId');
      final pdf = await upload('receipt.pdf', 'application/pdf', _pdf());
      expect(await secondReceipt.send(fileId: pdf, reference: reference), isNull);
      final taken = app.container.read(topUpReceiptProvider(second.id)).failure!;
      expect(topUpRefusals(taken, TopUpAction.receipt).map((r) => (r.field, r.text)), [
        ('reference', 'This reference was already used. Check the reference on your receipt.'),
      ]);
      expect(await secondReceipt.send(fileId: pdf), isNotNull);
      await backend.staff('rejectTopUp', [account.id, 'The transfer did not arrive', second.id]);
      await app.container.read(topUpProvider(second.id).notifier).refresh();
      final rejected = app.container.read(topUpProvider(second.id)).requireValue;
      expect((rejected.status, rejected.rejectionReason), (TopUpStatus.rejected, 'The transfer did not arrive'));
      await app.container.read(walletProvider.notifier).refresh();
      expect(app.container.read(walletProvider).requireValue.balance, _usd('25'));

      // Three unpaid top-ups are the most; a cancelled one makes room.
      final unpaid = [
        for (final amount in ['10', '11', '12']) await create(amount),
      ];
      expect(await refusal(wallet, method, '13'), ['You already have three unpaid top-ups. Pay or cancel one first.']);
      final cancel = app.hold(topUpCancelProvider(unpaid.first.id), topUpCancelProvider(unpaid.first.id).notifier);
      expect((await cancel.cancel())?.status, TopUpStatus.cancelled);
      await create('13');

      app.watch(topUpsProvider);
      await app.waitFor(topUpsProvider, (list) => list.value?.total == 6);
      final statuses = {
        for (final topUp in app.container.read(topUpsProvider).requireValue.items) topUp.id: topUp.status,
      };
      expect(statuses[first.id], TopUpStatus.credited);
      expect(statuses[second.id], TopUpStatus.rejected);
      expect(statuses[unpaid.first.id], TopUpStatus.cancelled);
    }, timeout: _long);

    test('a merchant adds funds with invoices and the approval arrives by itself', () async {
      final account = await _newAccount(backend, isMerchant: true);
      final app = RealApp();
      await app.signIn(account);
      final feed = app.watch(notificationFeedProvider);

      expect((await app.loaded(walletProvider)).balance, _usd('0'));
      app
        ..watch(invoicesProvider)
        ..watch(invoiceCountsProvider)
        ..watch(statementProvider);
      expect((await app.loaded(invoicesProvider)).isEmpty, isTrue);
      final none = await app.loaded(invoiceCountsProvider);
      expect((none.open, none.paid, none.voided), (0, 0, 0));
      final method = (await app.loaded(paymentMethodsProvider)).firstWhere((method) => method.code == 'wise');
      expect((method.kind, method.minAmount, method.maxAmount), (MethodKind.manual, _usd('50'), _usd('5000')));

      final form = app.hold(invoiceFormProvider, invoiceFormProvider.notifier);
      for (final sent in [method, method.copyWith(minAmount: _usd('0'))]) {
        // The second time the app does not know the minimum: the sentence then comes from the API's answer.
        expect(await form.send(method: sent, amount: '10'), isNull);
        final failure = app.container.read(invoiceFormProvider).failure!;
        final refusals = invoiceCreateRefusals(failure, method: method);
        expect((refusals.single.field, refusals.single.text), ('amount', r'The minimum for this method is $50.00.'));
      }

      Future<InvoiceDetail> create(String amount) async {
        final started = await form.send(method: method, amount: amount);
        expect(app.container.read(invoiceFormProvider).failure, isNull);
        expect(started, isA<InvoiceCreated>());
        return started!.detail;
      }

      final made = await create('120.5');
      final id = made.invoice.id;
      expect(
        (made.invoice.status, made.invoice.kind, made.invoice.netAmount, made.canSendReceipt),
        (InvoiceStatus.open, InvoiceKind.topup, _usd('120.5'), true),
      );
      expect(made.instructionsToShow, isNotEmpty);
      await app.waitFor(invoicesProvider, (list) => list.value?.items.length == 1);
      await app.waitFor(invoiceCountsProvider, (counts) => counts.value?.open == 1);

      app.watch(invoiceProvider(id));
      final shown = await app.loaded(invoiceProvider(id));
      final slot = fileUploadProvider((name: 'receipt', use: FileUse.merchantReceipt));
      final transfer = _pdf();
      app.watch(slot);
      await app.container
          .read(slot.notifier)
          .upload(UploadFile(name: 'transfer.pdf', mimeType: 'application/pdf', bytes: transfer));
      final fileId = (app.container.read(slot) as UploadDone).file.id;
      final receipt = app.hold(invoiceReceiptProvider(id), invoiceReceiptProvider(id).notifier);
      final payment = await receipt.send(shown, fileId: fileId, reference: 'TRANSFER-$id');
      expect(app.container.read(invoiceReceiptProvider(id)).failure, isNull);
      expect((payment!.status, payment.receiptFileId), (PaymentStatus.pending, fileId));
      await app.waitFor(invoiceProvider(id), (value) => value.value?.isAwaitingReview ?? false);
      // A screen that was not refreshed yet sends again.
      expect(await receipt.send(shown, fileId: fileId), isNull);
      final again = app.container.read(invoiceReceiptProvider(id)).failure!;
      expect(invoiceReceiptRefusals(again).single.text, startsWith('A receipt cannot be added now.'));

      if (!feed.isLive) await feed.liveChanges.firstWhere((live) => live);
      await backend.staff('approveTopUp', [account.id, id]);
      // Nothing is refreshed by the test from here: the live stream has to do it.
      await app.waitFor(walletProvider, (wallet) => wallet.value?.balance == _usd('120.5'));
      await app.waitFor(invoiceProvider(id), (value) => value.value?.invoice.status == InvoiceStatus.paid);
      await app.waitFor(invoicesProvider, (list) => list.value?.items.single.status == InvoiceStatus.paid);
      await app.waitFor(invoiceCountsProvider, (counts) => counts.value?.paid == 1 && counts.value?.open == 0);
      await app.waitFor(statementProvider, (list) => list.value?.items.length == 1);
      final line = app.container.read(statementProvider).requireValue.items.single;
      expect((line.kind, line.amount, line.balanceAfter), ('deposit', _usd('120.5'), _usd('120.5')));
      expect(await _staffBalance(backend, account.id), _usd('120.5'));

      final paid = app.container.read(invoiceProvider(id)).requireValue;
      expect((paid.payments.single.status, paid.instructionsToShow), (PaymentStatus.approved, null));
      expect(paid.invoice.paidAt, isNotNull);
      expect(paid.invoice.pdfFileId, isNotNull);
      Future<DownloadedFile> download(int file) async {
        final downloads = app.hold(fileDownloadProvider(file), fileDownloadProvider(file).notifier);
        final got = await downloads.download();
        expect(app.container.read(fileDownloadProvider(file)).failure, isNull);
        return got!;
      }

      final document = await download(paid.invoice.pdfFileId!);
      expect(latin1.decode(document.bytes.sublist(0, 5)), '%PDF-');
      expect((document.name, document.mimeType), ('${paid.invoice.number}.pdf', 'application/pdf'));
      expect((await download(paid.payments.single.receiptFileId!)).bytes, transfer);

      final open = (await create('75.25')).invoice;
      await app.waitFor(invoicesProvider, (list) => list.value?.total == 2);
      final filter = app.hold(invoiceFilterProvider, invoiceFilterProvider.notifier);
      Future<List<int>> listed(InvoiceFilter chosen) async {
        filter.choose(chosen);
        return [for (final invoice in (await app.loaded(invoicesProvider)).items) invoice.id];
      }

      expect(await listed(const InvoiceFilter(status: InvoiceStatus.open)), [open.id]);
      expect(await listed(const InvoiceFilter(status: InvoiceStatus.paid)), [id]);
      expect(await listed(const InvoiceFilter(status: InvoiceStatus.voided)), isEmpty);
      expect(await listed(const InvoiceFilter(kind: InvoiceKind.topup)), [open.id, id]);
      expect(await listed(const InvoiceFilter(kind: InvoiceKind.manual)), isEmpty);
      expect(await listed(InvoiceFilter(search: paid.invoice.number)), [id]);
      expect(await listed(const InvoiceFilter(sort: InvoiceSort.oldest)), [id, open.id]);
      expect(await listed(const InvoiceFilter(sort: InvoiceSort.totalUp)), [open.id, id]);
      expect(await listed(const InvoiceFilter(sort: InvoiceSort.totalDown)), [id, open.id]);
    }, timeout: _long);

    test('a merchant tries to pay through the crypto provider, which this machine cannot reach', () async {
      final account = await _newAccount(backend, isMerchant: true);
      final app = RealApp();
      await app.signIn(account);
      final methods = await app.loaded(paymentMethodsProvider);
      final crypto = methods.firstWhere((method) => method.kind == MethodKind.automatic);

      final form = app.hold(invoiceFormProvider, invoiceFormProvider.notifier);
      expect(await form.send(method: crypto, amount: '60'), isNull);
      final state = app.container.read(invoiceFormProvider);
      expect(state, isA<ActionFailed<InvoiceStart>>());
      final failure = state.failure! as ApiFailure;
      expect((failure.status, failure.code), (502, 'GATEWAY_ERROR'));
      expect(
        invoiceCreateRefusals(failure, method: crypto).single.text,
        allOf(isNot(isEmpty), isNot(contains('GATEWAY'))),
      );
      expect(app.launcher.tabs, isEmpty);

      // The API voided the invoice it had made, and the write was sent once.
      app.watch(invoicesProvider);
      final invoices = await app.loaded(invoicesProvider);
      expect(invoices.items.map((invoice) => invoice.status), [InvoiceStatus.voided]);
      app.watch(invoiceProvider(invoices.items.single.id));
      final voided = await app.loaded(invoiceProvider(invoices.items.single.id));
      expect((voided.paymentPage, voided.canSendReceipt, voided.instructionsToShow), (null, false, null));
      expect((await app.loaded(walletProvider)).balance, _usd('0'));
    }, timeout: _long);

    for (final isMerchant in [false, true]) {
      test('${isMerchant ? 'a merchant' : 'a customer'} pages through the whole statement', () async {
        final account = await _newAccount(backend, isMerchant: isMerchant);
        final amounts = [for (var i = 1; i <= 30; i++) '$i.00${'$i'.padLeft(2, '0')}'];
        for (var start = 0; start < amounts.length; start += 6) {
          await Future.wait([
            for (final amount in amounts.skip(start).take(6)) backend.staff('creditAccount', [account.id, amount]),
          ]);
        }
        final total = amounts.map(_usd).reduce((a, b) => a + b);
        final app = RealApp();
        await app.signIn(account);

        app
          ..watch(walletProvider)
          ..watch(statementProvider);
        expect((await app.loaded(walletProvider)).balance, total);
        expect(await _staffBalance(backend, account.id), total);
        final first = await app.loaded(statementProvider);
        expect((first.items.length, first.total, first.hasMore), (25, 30, true));
        await app.container.read(statementProvider.notifier).loadMore();
        final all = app.container.read(statementProvider).requireValue;
        expect((all.loadMoreFailure, all.items.length, all.total, all.hasMore), (null, 30, 30, false));
        final lines = all.items;
        expect({for (final line in lines) line.id}, hasLength(30));
        expect({for (final line in lines) line.amount}, amounts.map(_usd).toSet());
        // Newest first, and each balance follows from the one before it.
        expect(lines.first.balanceAfter, total);
        for (var i = 0; i < lines.length - 1; i++) {
          expect(lines[i].balanceAfter - lines[i].amount, lines[i + 1].balanceAfter, reason: 'line $i');
        }
        expect(
          statementKindName(isMerchant ? AccountFamily.client : AccountFamily.store, lines.first.kind),
          'Adjustment',
        );

        if (isMerchant) {
          final export = app.hold(statementExportProvider, statementExportProvider.notifier);
          final file = await export.export();
          expect(app.container.read(statementExportProvider).failure, isNull);
          expect(file!.name, endsWith('.csv'));
          expect(file.mimeType, startsWith('text/csv'));
          final rows = const LineSplitter().convert(utf8.decode(file.bytes)).where((row) => row.isNotEmpty).toList();
          expect(rows, hasLength(31));
          for (final amount in amounts) {
            expect(rows.where((row) => row.split(',').any((cell) => cell.replaceAll('"', '') == amount)), isNotEmpty);
          }
          return;
        }

        app.watch(statementRangeProvider);
        final range = app.container.read(statementRangeProvider.notifier);
        Future<int> totalIn({String? from, String? to}) async {
          expect(range.choose(from: from, to: to), isNull);
          return (await app.loaded(statementProvider)).total;
        }

        String day(DateTime time) => time.toUtc().toIso8601String().substring(0, 10);
        final newest = lines.first.createdAt;
        final oldest = lines.last.createdAt;
        expect(await totalIn(from: day(oldest), to: day(newest)), 30);
        expect(await totalIn(to: day(oldest.subtract(const Duration(days: 1)))), 0);
        expect(await totalIn(from: day(newest.add(const Duration(days: 1)))), 0);
        expect(range.choose(from: day(newest), to: day(oldest.subtract(const Duration(days: 1)))), isNotNull);
        expect(await totalIn(), 30);

        await backend.staff('freezeWallet', [account.id]);
        await app.container.read(walletProvider.notifier).refresh();
        final frozen = app.container.read(walletProvider).requireValue as RetailWallet;
        expect(frozen.frozenAt, isNotNull);
        final allows = app.container.read(walletCapabilitiesProvider)!;
        expect((allows.show, allows.canPay, allows.canAddFunds), (true, false, true));
        // Nothing of a balance on hold can be spent, so the API calls none of it available.
        expect((frozen.balance, frozen.available), (total, _usd('0')));
        expect(app.watch(homeBalanceProvider), isA<HomeAvailable>().having((h) => h.available, 'available', _usd('0')));
        // A bank transfer still works while the balance is on hold.
        final method = (await app.loaded(paymentMethodsProvider)).firstWhere((method) => method.code == 'cliq-e2e');
        expect(method.isUsable(walletOnHold: true), isTrue);
        final topUps = app.hold(topUpFormProvider, topUpFormProvider.notifier);
        expect(await topUps.send(wallet: frozen, method: method, amount: '10'), isA<TopUpCreated>());

        await backend.staff('unfreezeWallet', [account.id]);
        await app.container.read(walletProvider.notifier).refresh();
        expect((app.container.read(walletProvider).requireValue as RetailWallet).frozenAt, isNull);
        expect(app.container.read(walletCapabilitiesProvider)!.canPay, isTrue);
      }, timeout: _long);
    }
  });
}

extension on RealApp {
  /// The controller of [provider], kept alive as an open screen keeps it.
  N hold<N>(ProviderListenable<Object?> provider, ProviderListenable<N> notifier) {
    watch(provider);
    return container.read(notifier);
  }
}

const _long = Timeout(Duration(seconds: 90));

Money _usd(String amount) => Money.parse(amount, accountCurrency);

/// `LocalBackend.newAccount` from an address of its own: the API counts the password links it takes per address, and every
/// test file of a run would share this machine's one.
Future<TestAccount> _newAccount(LocalBackend backend, {bool isMerchant = false}) async {
  const password = 'Integration-Test-4821';
  final email = LocalBackend.freshEmail(isMerchant ? 'merchant' : 'retail');
  final id = await backend.staff('createAccount', [
    {'email': email, 'rank': isMerchant ? 'merchant' : 'retail'},
  ]);
  final link = await backend.mailedLink(email, path: '/set-password');
  final address = [10, for (var i = 0; i < 3; i++) 1 + Random().nextInt(253)].join('.');
  final headers = {'Origin': backend.environment.shopOrigin, 'x-forwarded-for': address};
  await Dio(BaseOptions(headers: headers)).postUri<void>(
    backend.environment.apiBaseUrl.resolve('/client/auth/password/reset'),
    data: {'token': Uri.parse(link).queryParameters['token'], 'password': password},
  );
  return (id: id! as int, email: email, password: password, isMerchant: isMerchant);
}

const _pngHead = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==';

// The API takes the same bytes for one payment only, whoever sends them: each receipt is a file of its own.
Uint8List _png() => Uint8List.fromList([...base64Decode(_pngHead), ...utf8.encode(LocalBackend.freshEmail())]);

Uint8List _pdf() => Uint8List.fromList(utf8.encode('%PDF-1.4\n% ${LocalBackend.freshEmail()}\n%%EOF\n'));

Future<Money> _staffBalance(LocalBackend backend, int account) async {
  final wallet = await backend.staff('accountWallet', [account]) as Map<String, dynamic>;
  return _usd(wallet['balance'] as String);
}
