import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:meta/meta.dart';

/// What a list screen shows: the rows so far, how many there are, and how the next page stands.
@immutable
final class PagedState<T> {
  const PagedState({
    required this.items,
    required this.total,
    required this.nextStart,
    this.isLoadingMore = false,
    this.loadMoreFailure,
  });

  final List<T> items;
  final int total;

  /// The row the next page starts at. It counts rows the API sent, not [items]: rows seen twice are dropped.
  final int nextStart;
  final bool isLoadingMore;

  /// Why the last "load more" failed; the rows stay. Cleared by the next try.
  final Failure? loadMoreFailure;

  bool get hasMore => nextStart < total;
  bool get isEmpty => items.isEmpty;

  PagedState<T> _next({bool isLoading = false, Failure? failure}) =>
      PagedState(items: items, total: total, nextStart: nextStart, isLoadingMore: isLoading, loadMoreFailure: failure);

  /// The same list after rows were added or removed on both sides, here and at the API.
  PagedState<T> _edited(List<T> edited) {
    final change = edited.length - items.length;
    return PagedState(
      items: List.unmodifiable(edited),
      total: max(0, total + change),
      // Reading a row twice is harmless, missing one is not: a new row moves the next page only at the end of the list.
      nextStart: change > 0 && hasMore ? nextStart : max(0, nextStart + change),
      isLoadingMore: isLoadingMore,
      loadMoreFailure: loadMoreFailure,
    );
  }
}

/// Asks the API for the rows from [start], at most [limit].
typedef ReadPage<T> = Future<Page<T>> Function(int start, int limit, RequestCancellation cancellation);

/// A list that loads page by page. Subclasses say how to read a page and how to name a row.
///
/// Every reload cancels what was running, so an old answer never lands on a new list. Like `RefreshableNotifier` it keeps
/// nothing of the list before when `build` runs again: another account, another filter.
abstract class PagedNotifier<T> extends Notifier<AsyncValue<PagedState<T>>> {
  late ReadPage<T> _read;
  RequestCancellation _running = RequestCancellation();

  /// The refresh that gave the list on screen: a page that belongs to an older list is dropped.
  RequestCancellation? _shown;

  int get pageSize => 25;

  /// What to read. It runs in every `build`: watch here what the list depends on (its filter, and `ref.watchAccountScope()` first
  /// for the rows of an account), and use only what was watched in the function you return. A `Failure` thrown here becomes the
  /// state.
  @protected
  ReadPage<T> source();

  /// What makes a row unique. A row that moved to the next page while the person scrolled is shown once.
  @protected
  Object idOf(T item);

  @override
  AsyncValue<PagedState<T>> build() {
    ref.onDispose(() => _running.cancel());
    try {
      _read = source();
    } on Failure catch (failure, stack) {
      _read = (_, _, _) => Future.error(failure, stack);
      return AsyncError(failure, stack);
    }
    unawaited(_loadFirst());
    return AsyncLoading<PagedState<T>>();
  }

  /// Loads the first page again and keeps the rows on screen until it is there. A failure keeps them too, and is returned.
  Future<Failure?> refresh() async {
    if (!ref.mounted) return null;
    // The "load more" that this cancels must not leave its spinner behind.
    if (state.value case final current? when current.isLoadingMore) state = AsyncData(current._next());
    return _loadFirst();
  }

  Future<Failure?> _loadFirst() async {
    _running.cancel();
    final running = _running = RequestCancellation();
    try {
      final page = await _read(0, pageSize, running);
      if (!_isOver(running)) {
        _shown = running;
        state = AsyncData(
          PagedState(
            items: List.unmodifiable(page.items),
            total: page.total,
            nextStart: page.nextStart ?? page.items.length,
          ),
        );
      }
      return null;
    } on CancelledFailure {
      return null;
    } on Failure catch (failure, stack) {
      if (!_isOver(running) && !state.hasValue) state = AsyncError(failure, stack);
      return failure;
    }
  }

  /// Whether the list that [running] belongs to is over. A change that `source` watched ends it only when `build` runs again,
  /// which can wait for the next frame; reading the state runs it now.
  bool _isOver(RequestCancellation running) {
    // Without a screen there may be no state left to read.
    if (!running.isCancelled) state;
    return running.isCancelled;
  }

  /// Loads the next page. Does nothing while a page is loading, at the end, or before the first page.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;
    final running = _running;
    final list = _shown;
    PagedState<T>? latest() => !_isOver(running) && identical(list, _shown) ? state.value : null;
    state = AsyncData(current._next(isLoading: true));
    try {
      final page = await _read(current.nextStart, pageSize, running);
      final before = latest();
      if (before == null) return;
      final known = before.items.map(idOf).toSet();
      state = AsyncData(
        PagedState(
          items: List.unmodifiable([
            ...before.items,
            for (final item in page.items)
              if (known.add(idOf(item))) item,
          ]),
          // An empty page means the list got shorter meanwhile: this is the end, whatever the total says.
          total: page.items.isEmpty && page.nextStart == null ? before.nextStart : page.total,
          nextStart: page.nextStart ?? before.nextStart + page.items.length,
        ),
      );
    } on Failure catch (failure) {
      final before = latest();
      if (before != null) state = AsyncData(before._next(failure: failure is CancelledFailure ? null : failure));
    }
  }

  /// Changes the rows on screen (a live event, an action's answer) without a request. Rows that [edit] adds or leaves out
  /// were added or removed at the API too, so the total and the next page follow.
  @protected
  void editItems(List<T> Function(List<T> items) edit) {
    final current = state.value;
    if (current != null) state = AsyncData(current._edited(edit(current.items)));
  }

  /// Puts the new version of a row in the place of the old one. A row that is not on screen is ignored.
  @protected
  void replaceItem(T item) => editItems((items) => [for (final old in items) idOf(old) == idOf(item) ? item : old]);
}
