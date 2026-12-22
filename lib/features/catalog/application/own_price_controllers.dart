import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

/// The merchant's own prices of the services on screen, by service id. The ids asked for in one turn are read together;
/// another account forgets them all.
final class OwnPricesController extends Notifier<Map<int, OwnPriceState>> with BuildLife<Map<int, OwnPriceState>> {
  static const _batch = 100;
  static const _freshFor = Duration(minutes: 5);
  static const _retryAfter = Duration(seconds: 10);

  /// The services on screen. It follows their providers, not the account.
  final _wanted = <int>{};
  final _reading = <int>{};
  final _readAt = <int, DateTime>{};
  final _failedAt = <int, DateTime>{};
  Timer? _queued;
  RequestCancellation _reads = RequestCancellation();
  bool _merchant = false;

  /// Raised when prices change: an answer of an earlier round is dropped.
  int _round = 0;

  @override
  Map<int, OwnPriceState> build() {
    _merchant = ref.watch(accountScopeOrNullProvider)?.isMerchant ?? false;
    final reads = _reads = RequestCancellation();
    _reading.clear();
    _readAt.clear();
    _failedAt.clear();
    ref.onDispose(() {
      reads.cancel();
      _queued?.cancel();
      _queued = null;
    });
    if (_merchant) {
      ref.refreshOnLive({'price'}, _readAgain);
      _schedule();
    }
    return const {};
  }

  /// A service is on screen. The function returned says that it is gone.
  void Function() want(int id) {
    _wanted.add(id);
    _schedule();
    return () => _wanted.remove(id);
  }

  /// Reads the prices on screen again now, for a person who asks for it. What is shown stays until the answer is there.
  Future<void> refresh() async {
    // Applies an account change that is due.
    state;
    if (!_merchant) return;
    _outdate();
    _queued?.cancel();
    await _read();
  }

  void _schedule() {
    if (_merchant) _queued ??= Timer(Duration.zero, _read);
  }

  void _readAgain() {
    _outdate();
    _schedule();
  }

  void _outdate() {
    _round++;
    _reading.clear();
    _readAt.clear();
    _failedAt.clear();
    // A price that is not on screen is read when it is asked for again.
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (_wanted.contains(key)) key: value,
    };
  }

  Future<void> _read() async {
    _queued = null;
    final ref = this.ref;
    if (isOver(ref)) return;
    final now = ref.read(clockProvider)();
    final ids = [
      for (final id in _wanted)
        if (!_reading.contains(id) && _isDue(id, now)) id,
    ]..sort();
    _reading.addAll(ids);
    final reads = _reads;
    final round = _round;
    await Future.wait([
      for (var from = 0; from < ids.length; from += _batch)
        _readBatch(ref, ids.sublist(from, min(from + _batch, ids.length)), reads, round),
    ]);
  }

  bool _isDue(int id, DateTime now) {
    if (_failedAt[id] case final failed?) return now.difference(failed) >= _retryAfter;
    final read = _readAt[id];
    return read == null || now.difference(read) >= _freshFor;
  }

  Future<void> _readBatch(Ref ref, List<int> ids, RequestCancellation reads, int round) async {
    Map<int, Money>? prices;
    try {
      prices = await ref.read(catalogRepositoryProvider).ownPrices(ids, cancellation: reads);
    } on Failure {
      prices = null;
    }
    if (isOver(ref) || round != _round) return;
    final now = ref.read(clockProvider)();
    final next = {...state};
    for (final id in ids) {
      _reading.remove(id);
      if (prices == null) {
        _failedAt[id] = now;
        // A price already shown stays: it is still the account's own.
        next[id] ??= const OwnPriceState.failed();
      } else {
        _readAt[id] = now;
        _failedAt.remove(id);
        final price = prices[id];
        next[id] = price == null ? const OwnPriceState.unavailable() : OwnPriceState.own(price);
      }
    }
    state = next;
  }
}

final ownPricesProvider = NotifierProvider<OwnPricesController, Map<int, OwnPriceState>>(OwnPricesController.new);

/// What a card of the service with this id shows as its price. Only a merchant account reads anything.
final ownPriceProvider = Provider.autoDispose.family<OwnPriceState, int>((ref, id) {
  switch (ref.watch(sessionControllerProvider)) {
    case SessionRestoring():
      return const OwnPriceState.pending();
    case SessionUnreachable():
      return const OwnPriceState.failed();
    case SignedIn(:final account) when account.scope.isMerchant:
      final price = ref.watch(ownPricesProvider.select((prices) => prices[id]));
      ref.onDispose(ref.watch(ownPricesProvider.notifier).want(id));
      return price ?? const OwnPriceState.pending();
    case SignedOut() || SignInPending() || SignedIn():
      return const OwnPriceState.public();
  }
});

/// Whether a price that sums up many services, like the lowest of the catalog, may be shown: never to a merchant, and not
/// before it is known who is looking.
final publicPricesShownProvider = Provider.autoDispose<bool>(
  (ref) => switch (ref.watch(sessionControllerProvider)) {
    SessionRestoring() || SessionUnreachable() => false,
    SignedIn(:final account) => !account.scope.isMerchant,
    SignedOut() || SignInPending() => true,
  },
);
