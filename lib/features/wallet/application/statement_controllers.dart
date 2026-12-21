import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/account_family_scope.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';

/// The days the retail statement is narrowed to.
final class StatementRangeController extends Notifier<StatementRange> {
  @override
  StatementRange build() {
    ref.watch(accountScopeOrNullProvider);
    return const StatementRange.all();
  }

  /// Narrows the statement to these days. A start after the end changes nothing and is returned as the problem.
  FieldIssue? choose({String? from, String? to}) {
    final range = StatementRange(from: from, to: to);
    if (range.issue case final issue?) return issue;
    state = range;
    return null;
  }
}

final statementRangeProvider = NotifierProvider.autoDispose<StatementRangeController, StatementRange>(
  StatementRangeController.new,
);

/// The statement of the signed-in account, a page at a time. Only a retail one follows [statementRangeProvider].
final class StatementController extends PagedNotifier<StatementLine> {
  @override
  ReadPage<StatementLine> source() {
    final family = ref.watchAccountScope().family;
    final repository = ref.watch(walletRepositoryProvider);
    final range = family.isMerchant ? const StatementRange.all() : ref.watch(statementRangeProvider);
    ref.refreshOnLive({...moneyEvents, 'order'}, () => unawaited(refresh()));
    return (start, limit, cancellation) =>
        repository.statement(family, start: start, limit: limit, range: range, cancellation: cancellation);
  }

  @override
  Object idOf(StatementLine item) => item.id;
}

final statementProvider = NotifierProvider.autoDispose<StatementController, AsyncValue<PagedState<StatementLine>>>(
  StatementController.new,
);

/// The merchant's whole statement as a CSV file.
final class StatementExportController extends ActionNotifier<DownloadedFile> {
  @override
  ActionState<DownloadedFile> build() {
    ref.watch(accountScopeOrNullProvider);
    return super.build();
  }

  Future<DownloadedFile?> export() {
    final ref = this.ref;
    return perform(() async {
      ref.requireFamily(AccountFamily.client);
      final file = await ref.read(walletRepositoryProvider).statementCsv();
      // Signed out on the way: the file belongs to nobody who is here now.
      if (!ref.mounted) throw const CancelledFailure();
      return file;
    });
  }
}

final statementExportProvider = NotifierProvider.autoDispose<StatementExportController, ActionState<DownloadedFile>>(
  StatementExportController.new,
);
