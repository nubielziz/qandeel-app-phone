import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';

/// Follows one top-up after its payment page was opened, or when the person came back from it: it is read at once, then again
/// and again while the app is in front, until it is final. After two minutes it says that nothing came and asks less often, or
/// at once when the live stream speaks of money.
///
/// The payment page hides the app, so the two minutes start again when the app comes back. On an iPhone the page is a sheet and
/// the app never was away.
final class ReturnCheckController extends Notifier<ReturnCheck> with BuildLife<ReturnCheck> {
  ReturnCheckController(this.id);

  final int id;

  RequestCancellation _reads = RequestCancellation();
  Timer? _next;
  late DateTime _since;

  /// What the API said last, also while the state says that nothing came in time.
  ReturnCheck _seen = const AwaitingPayment();

  /// Until when the API asked not to be asked again.
  DateTime? _notBefore;
  bool _isReading = false;

  @override
  ReturnCheck build() {
    final scope = ref.watch(accountScopeOrNullProvider);
    final reads = _reads = RequestCancellation();
    _seen = const AwaitingPayment();
    _notBefore = null;
    _isReading = false;
    ref.onDispose(() {
      reads.cancel();
      _next?.cancel();
    });
    if (scope == null || scope.isMerchant) return const TopUpNotAvailable();
    _since = ref.watch(clockProvider)();
    ref
      ..listen(appActiveProvider, (_, active) => active ? _resume() : _next?.cancel())
      // A check that still runs asks every few seconds anyway.
      ..refreshOnLive(moneyEvents, () {
        if (state is CheckTimedOut) _schedule(_rest);
      });
    _schedule(Duration.zero);
    return const AwaitingPayment();
  }

  void _schedule(Duration wait) {
    _next?.cancel();
    if (ref.read(appActiveProvider)) _next = Timer(wait, () => unawaited(_read()));
  }

  /// How long the API still wants to be left alone.
  Duration get _rest {
    final rest = _notBefore?.difference(ref.read(clockProvider)()) ?? Duration.zero;
    return rest.isNegative ? Duration.zero : rest;
  }

  /// Starts the two minutes again after they ran out: the payment page is opened once more, or the person asks again.
  void checkAgain() {
    if (state is CheckTimedOut) _resume();
  }

  void _resume() {
    if (state.isOver) return;
    final rest = _rest;
    // The two minutes start again, unless the API asked to wait longer than that.
    if (rest <= returnCheckWindow) {
      if (state is CheckTimedOut) state = _seen;
      _since = ref.read(clockProvider)();
    }
    _schedule(rest);
  }

  Future<void> _read() async {
    final ref = this.ref;
    if (isOver(ref) || _isReading) return;
    _isReading = true;
    final reads = _reads;
    Duration? retryAfter;
    try {
      final topUp = await ref.read(topUpRepositoryProvider).topUp(id, cancellation: reads);
      if (isOver(ref)) return;
      final found = returnCheckOf(topUp);
      final isNews = found != _seen;
      _seen = found;
      if (state is! CheckTimedOut) {
        state = found;
      } else if (isNews) {
        state = found;
        _since = ref.read(clockProvider)();
      }
    } on Failure catch (failure) {
      if (isOver(ref)) return;
      if (failure case ApiFailure(status: 404)) state = const TopUpNotAvailable();
      // Any other failure waits for the next read.
      if (failure case ApiFailure(retryAfter: final wait?)) retryAfter = wait;
    }
    _isReading = false;
    if (state is TopUpNotAvailable) return;
    if (state.isOver) {
      _finish();
      return;
    }

    final now = ref.read(clockProvider)();
    _notBefore = retryAfter == null ? null : now.add(retryAfter);
    // No time runs out while the app is away: coming back starts it again.
    final spent = ref.read(appActiveProvider) ? now.difference(_since) : Duration.zero;
    if (state is! CheckTimedOut && spent + returnCheckDelay(state, retryAfter: retryAfter) > returnCheckWindow) {
      state = const CheckTimedOut();
      _finish();
    }
    _schedule(returnCheckDelay(state, retryAfter: retryAfter));
  }

  /// At the end, and when nothing came in time: the wallet, the lists and the top-up itself are read again.
  void _finish() => ref.read(walletViewsProvider).refresh(topUp: id);
}

final returnCheckProvider = NotifierProvider.autoDispose.family<ReturnCheckController, ReturnCheck, int>(
  ReturnCheckController.new,
);
