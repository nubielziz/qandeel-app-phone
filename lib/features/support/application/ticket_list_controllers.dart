import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_event.dart';
import 'package:imei_hub/features/support/domain/unread_tickets.dart';

/// The statuses the list shows; empty means all.
final class TicketStatusFilter extends Notifier<Set<TicketStatus>> {
  @override
  Set<TicketStatus> build() {
    ref.watch(accountScopeOrNullProvider);
    return const {};
  }

  void show(Set<TicketStatus> statuses) => state = Set.unmodifiable(statuses);
}

final ticketStatusFilterProvider = NotifierProvider.autoDispose<TicketStatusFilter, Set<TicketStatus>>(
  TicketStatusFilter.new,
);

/// The tickets of the signed-in account, newest activity first, kept up to date by the account's live stream.
final class TicketListController extends PagedNotifier<TicketRow> {
  @override
  ReadPage<TicketRow> source() {
    final family = ref.watchAccountScope().family;
    final statuses = ref.watch(ticketStatusFilterProvider);
    final repository = ref.watch(supportRepositoryProvider);
    ref.refreshOnTicketChanges(() => unawaited(refresh()));
    return (start, limit, cancellation) =>
        repository.list(family, start: start, limit: limit, statuses: statuses, cancellation: cancellation);
  }

  @override
  Object idOf(TicketRow item) => item.number;
}

final ticketListProvider = NotifierProvider.autoDispose<TicketListController, AsyncValue<PagedState<TicketRow>>>(
  TicketListController.new,
);

/// Whether Support gets a dot: support wrote something on one of the account's tickets that the person has not seen.
/// Signed out there is no dot and no request.
final class UnreadTicketsController extends Notifier<bool> {
  static const _navigationGap = Duration(seconds: 15);

  Future<Set<String>> Function(RequestCancellation cancellation)? _fetch;
  RequestCancellation _life = RequestCancellation();

  /// The numbers of the unread tickets; null before the first read.
  Set<String>? _unread;
  DateTime? _readAt;
  bool _reading = false;
  bool _again = false;

  @override
  bool build() {
    final life = _life = RequestCancellation();
    ref.onDispose(life.cancel);
    _fetch = null;
    _unread = null;
    _readAt = null;
    _reading = false;
    _again = false;
    final family = ref.watch(accountScopeOrNullProvider)?.family;
    if (family == null) return false;
    final repository = ref.watch(supportRepositoryProvider);
    _fetch = (cancellation) async {
      final page = await repository.list(family, start: 0, limit: unreadScan, cancellation: cancellation);
      return unreadNumbers(page.items);
    };
    if (ref.watch(accountStreamProvider) case final connection?) {
      ref.listenToTickets(connection, onEvent: _on, onReadAgain: () => unawaited(_read()));
    }
    unawaited(_read());
    return false;
  }

  /// Call it on every navigation: the list is read again, at most every 15 seconds.
  Future<void> onNavigation() async {
    final readAt = _readAt;
    if (_reading) return;
    if (readAt != null) {
      final passed = ref.read(clockProvider)().difference(readAt);
      // A device clock that was set back does not stop the reading.
      if (!passed.isNegative && passed < _navigationGap) return;
    }
    await _read();
  }

  /// One read at a time; a wish during a read gives one more after it.
  Future<void> _read() async {
    if (_reading) {
      _again = true;
      return;
    }
    _reading = true;
    final life = _life;
    do {
      _again = false;
      final fetch = _fetch;
      if (fetch == null) break;
      try {
        final unread = await fetch(life);
        if (life.isCancelled) return;
        _show(unread);
      } on Failure catch (failure) {
        if (life.isCancelled) return;
        // The session is gone: nothing is asked again until another account is here.
        if (failure case ApiFailure(status: 401 || 403)) _fetch = null;
      }
      _readAt = ref.read(clockProvider)();
    } while (_again);
    _reading = false;
  }

  void _show(Set<String> unread) {
    _unread = unread;
    state = unread.isNotEmpty;
  }

  void _on(TicketEvent event) {
    if (_unread case final unread?) _show(unreadAfter(unread, event));
  }
}

final unreadTicketsProvider = NotifierProvider<UnreadTicketsController, bool>(UnreadTicketsController.new);

/// The tickets a guest opened on this device, newest first; empty while somebody is signed in.
final class GuestTicketsController extends Notifier<List<AccessToken>> {
  @override
  List<AccessToken> build() {
    if (ref.watch(accountScopeOrNullProvider) == null) unawaited(_load());
    return const [];
  }

  Future<void> _load() async {
    final ref = this.ref;
    final tickets = await ref.read(guestTicketsProvider).all();
    if (ref.mounted) state = tickets;
  }
}

final guestTicketListProvider = NotifierProvider.autoDispose<GuestTicketsController, List<AccessToken>>(
  GuestTicketsController.new,
);
