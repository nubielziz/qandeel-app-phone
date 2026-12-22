import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/account/application/account_providers.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The connection of the account with the shop's bot. "I have connected" is `refresh()`.
///
/// While a link waits, it is read again when the app comes back to the front and once when the link runs out.
final class TelegramController extends RefreshableNotifier<TelegramState> {
  /// A timer that fires a moment early must still find the link run out.
  static const _slack = Duration(milliseconds: 500);

  Timer? _expiry;
  DateTime? _lastRead;

  @override
  Read<TelegramState> source() {
    final family = ref.watchAccountScope().family;
    final repository = ref.watch(accountRepositoryProvider(family));
    final clock = ref.watch(clockProvider);
    _lastRead = null;
    ref.onDispose(() => _expiry?.cancel());
    ref.listen(appActiveProvider, (_, active) {
      if (active && state.value is TelegramWaiting && mayReread(_lastRead, clock())) unawaited(_readOnReturn());
    });
    return (cancellation) async {
      _lastRead = clock();
      try {
        final status = await repository.telegramStatus(cancellation: cancellation);
        if (cancellation.isCancelled) throw const CancelledFailure();
        return telegramAfterRead(state.value, status, clock());
      } on Failure {
        if (cancellation.isCancelled) rethrow;
        // A card that was never read is not offered; one on screen stays as it is.
        final shown = state.value;
        if (shown != null && shown is! TelegramUnavailable) rethrow;
        return const TelegramState.unavailable();
      }
    };
  }

  /// Shows the link that was just made and watches its end.
  void linkMade(TelegramLink link) {
    if (!ref.mounted) return;
    final now = ref.read(clockProvider)();
    final counted = link.countedFrom(now);
    final waiting = TelegramState.waiting(counted);
    show(waiting);
    _expiry?.cancel();
    _expiry = Timer(counted.expiresAt.difference(now) + _slack, () => unawaited(_expire(waiting)));
  }

  void disconnected() {
    if (!ref.mounted) return;
    _expiry?.cancel();
    show(const TelegramState.start());
  }

  Future<void> _readOnReturn() async {
    final ref = this.ref;
    await refresh();
    if (!ref.mounted) return;
    // The read failed: a link that ran out meanwhile ends by the clock. The timer is late after the app was asleep.
    if (state.value case TelegramWaiting(:final link) when link.hasExpired(ref.read(clockProvider)())) _end();
  }

  Future<void> _expire(TelegramState waiting) async {
    if (state.value != waiting) return;
    final ref = this.ref;
    if (mayReread(_lastRead, ref.read(clockProvider)())) await refresh();
    // The read failed or was too soon: the clock alone ends the link. A read that still runs may yet find it connected.
    if (ref.mounted && state.value == waiting) _end();
  }

  /// Not `show()`: a read that still runs may yet find the chat connected.
  void _end() => state = const AsyncData(TelegramState.start(expired: true));
}

final telegramProvider = NotifierProvider.autoDispose<TelegramController, AsyncValue<TelegramState>>(
  TelegramController.new,
);

/// Connecting and disconnecting; one at a time. The result shows in [telegramProvider].
final class TelegramActionController extends AccountActionNotifier<void> {
  /// Asks for a new one-time link; an earlier one stops working.
  Future<void> connect() => perform(() async {
    final ref = this.ref;
    final (account, repository) = accountCall(ref);
    final link = await repository.createTelegramLink();
    // The link of an account that is gone by now is never shown.
    if (!ref.mounted || ref.read(accountScopeOrNullProvider) != account.scope) return;
    ref.read(telegramProvider.notifier).linkMade(link);
  });

  Future<void> disconnect() => perform(() async {
    final ref = this.ref;
    final (account, repository) = accountCall(ref);
    bool isGone() => !ref.mounted || ref.read(accountScopeOrNullProvider) != account.scope;
    try {
      await repository.removeTelegramLink();
    } on Failure catch (failure) {
      if (!failure.isOutcomeUnknown || isGone()) rethrow;
      // Nobody knows whether it was carried out: the connection itself tells.
      final unread = await ref.read(telegramProvider.notifier).refresh();
      if (isGone()) return;
      if (unread != null || ref.read(telegramProvider).value is TelegramConnected) rethrow;
      return;
    }
    if (!isGone()) ref.read(telegramProvider.notifier).disconnected();
  });
}

final telegramActionProvider = NotifierProvider.autoDispose<TelegramActionController, ActionState<void>>(
  TelegramActionController.new,
);
