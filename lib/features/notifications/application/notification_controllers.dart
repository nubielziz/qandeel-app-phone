import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/notifications/data/api_notifications_repository.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/notifications/domain/notifications_repository.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => ApiNotificationsRepository(ref.watch(apiClientProvider)),
);

/// The inbox, newest first, kept up to date while it is on screen.
final class NotificationListController extends PagedNotifier<NotificationItem> {
  NotificationListController(this.view);

  final NotificationView view;
  late DateTime Function() _clock;

  @override
  int get pageSize => 20;

  @override
  int get maxPageSize => 100;

  @override
  Object idOf(NotificationItem item) => item.id;

  @override
  ReadPage<NotificationItem> source() {
    final family = ref.watchAccountScope().family;
    final repository = ref.watch(notificationsRepositoryProvider);
    _clock = ref.watch(clockProvider);
    final reader = ref.watch(notificationReaderProvider);
    final feed = ref.watch(notificationFeedProvider);
    final events = feed.events.listen(_apply);
    ref.onDispose(events.cancel);
    return (start, limit, cancellation) async {
      var from = start;
      // The first page is asked for while there is no list yet.
      int nextStart() => from > 0 ? state.value?.nextStart ?? 0 : 0;
      while (true) {
        final sending = reader.sending;
        final expected = nextStart();
        // The answer can be older than what happens while it is on its way: that is applied to it too.
        final meanwhile = <NotificationEvent>[];
        final heard = feed.events.listen(meanwhile.add);
        try {
          final page = await repository.items(
            family,
            unreadOnly: view == NotificationView.unread,
            start: from,
            limit: limit,
            cancellation: cancellation,
          );
          // A row above a later page was read while it was asked for. The API may have stored that before it answered, and
          // then the page starts past a row nobody has seen: it is asked for again, from where it starts now.
          final moved = cancellation.isCancelled ? 0 : expected - nextStart();
          if (moved > 0) {
            from = max(0, from - moved);
            continue;
          }
          return _caughtUp(page, meanwhile, start: from, sending: sending);
        } finally {
          unawaited(heard.cancel());
        }
      }
    };
  }

  /// The page asked for from [start] after [events]. An arrived item belongs to the first page only. [sending] are the items
  /// whose read was on its way when it was asked for.
  Page<NotificationItem> _caughtUp(
    Page<NotificationItem> page,
    List<NotificationEvent> events, {
    required int start,
    required Set<int> sending,
  }) {
    final isFirst = start == 0;
    var items = page.items;
    for (final event in events) {
      items = switch (event) {
        NotificationArrived(:final item) when isFirst => withArrived(items, item, view),
        NotificationsRead() => withRead(items, event, view, _clock().toUtc()),
        _ => items,
      };
    }
    final sent = page.items.length;
    // An empty page stays as it is: it is how the end of the list shows.
    if (!isFirst && view == NotificationView.unread && sent > 0) {
      // The API may not have stored these reads when it answered. Once it has, the rows behind them are that much further up;
      // where it already had, a row is only read twice.
      final read = {
        ...sending,
        for (final event in events)
          if (event is NotificationsRead) ...event.ids,
      }.length;
      return Page(items: items, total: max(0, page.total - read), nextStart: max(0, start + sent - read));
    }
    final change = items.length - sent;
    return Page(
      items: items,
      total: max(0, page.total + change),
      // As for a list on screen: an added row moves the next page only where the list ended with this one.
      nextStart: isFirst && change > 0 && sent < page.total ? sent : null,
    );
  }

  void _apply(NotificationEvent event) {
    switch (event) {
      case NotificationArrived(:final item):
        editItems((items) => withArrived(items, item, view));
      case NotificationsRead():
        editItems((items) => withRead(items, event, view, _clock().toUtc()));
        // Rows of pages that are not loaded were read too: only the API knows how many unread ones are left.
        // Before the first page it is not known whether there are more.
        if (event.all && view == NotificationView.unread && (state.value?.hasMore ?? true)) unawaited(reread());
      case NotificationsOutdated():
        unawaited(reread());
      case UnreadChanged():
        break;
    }
  }
}

final notificationListProvider = NotifierProvider.autoDispose
    .family<NotificationListController, AsyncValue<PagedState<NotificationItem>>, NotificationView>(
      NotificationListController.new,
    );

/// Marks single items read. Several can be on their way at once, so it is not one [ActionNotifier].
final class NotificationReader {
  NotificationReader(this._ref);

  final Ref _ref;
  final Set<int> _sending = {};

  /// The items whose read is on its way: the API may still count them as unread.
  Set<int> get sending => {..._sending};

  /// Shows the item as read at once and tells the API; an item that is read sends nothing. Returns the failure the person
  /// should be told: the lists are then read again. An item that is gone (404) is no failure.
  Future<Failure?> markRead(NotificationItem item) async {
    final family = _ref.read(accountScopeOrNullProvider)?.family;
    if (family == null || !item.isUnread || !_sending.add(item.id)) return null;
    final repository = _ref.read(notificationsRepositoryProvider);
    final feed = _ref.read(notificationFeedProvider);
    final count = _ref.read(unreadCountProvider.notifier);
    final read = NotificationsRead(ids: {item.id});
    feed.add(read);
    Failure? failure;
    try {
      await repository.markRead(family, item.id);
    } on Failure catch (caught) {
      failure = caught;
    } finally {
      _sending.remove(item.id);
    }
    // Reading the provider applies an account change that is due, such as the sign-out after a 401.
    if (!identical(_ref.read(notificationFeedProvider), feed)) return null;
    // A list that was read while this was on its way can show the item unread, so a success is told again.
    feed.add(failure == null ? read : const NotificationsOutdated());
    unawaited(count.refresh());
    return failure is ApiFailure && failure.status == 404 ? null : failure;
  }

  /// The person followed the item's link, or a service of its price notice: it is read, and nobody waits for it.
  void opened(NotificationItem item) => unawaited(markRead(item));
}

final notificationReaderProvider = Provider<NotificationReader>(NotificationReader.new);

/// "Mark all as read". The result is how many items were marked.
final class MarkAllReadController extends AccountActionNotifier<int> {
  /// Marks everything up to the newest item of [shown], so that what arrives meanwhile stays unread. Does nothing for an
  /// empty list.
  Future<void> markAll(List<NotificationItem> shown) async {
    final family = ref.read(accountScopeOrNullProvider)?.family;
    final upToId = newestIdOf(shown);
    if (family == null || upToId == 0) return;
    final repository = ref.read(notificationsRepositoryProvider);
    final feed = ref.read(notificationFeedProvider);
    final count = ref.read(unreadCountProvider.notifier);
    await perform(() async {
      final marked = await repository.markAllRead(family, upToId: upToId);
      if (!feed.isClosed) {
        feed.add(NotificationsRead(all: true, upToId: upToId));
        unawaited(count.refresh());
      }
      return marked;
    });
  }
}

final markAllReadProvider = NotifierProvider.autoDispose<MarkAllReadController, ActionState<int>>(
  MarkAllReadController.new,
);
