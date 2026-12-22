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
/// The reads of one list wait for each other: a page that is asked for while the rows before it are read again could leave a
/// gap. [refresh] starts the list again and cancels what was running, so an old answer never lands on a new list. Like
/// `RefreshableNotifier` it keeps nothing of the list before when `build` runs again: another account, another filter.
abstract class PagedNotifier<T> extends Notifier<AsyncValue<PagedState<T>>> {
  late ReadPage<T> _read;

  /// Belongs to the list since its last start; everything that reads it stops with it.
  RequestCancellation _running = RequestCancellation();

  /// The read that ends last. Null: nothing runs.
  Future<void>? _last;

  /// A [reread] that waits for its turn. It serves everyone who asks until then.
  bool _isRereadWaiting = false;

  /// How often [editItems] changed the rows.
  int _edits = 0;

  int get pageSize => 25;

  /// The most rows the API gives at once, for [reread].
  @protected
  int get maxPageSize => 1000;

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
    unawaited(_start());
    return AsyncLoading<PagedState<T>>();
  }

  /// Starts the list again at its first page, for a person who asks for it, and keeps the rows on screen until that is there.
  /// A failure keeps them too, and is returned.
  Future<Failure?> refresh() async {
    if (!ref.mounted) return null;
    // The "load more" that this cancels must not leave its spinner behind.
    if (state.value case final current? when current.isLoadingMore) state = AsyncData(current._next());
    return _start();
  }

  /// Reads all rows on screen again, for a change that nobody asked to see (a live event, the end of an action): the list keeps
  /// its length, and the person their place in it. A failure keeps the rows.
  Future<void> reread() async {
    if (!ref.mounted || _isRereadWaiting) return;
    // Applies an account change that is due.
    state;
    _isRereadWaiting = true;
    await _inTurn((running) {
      _isRereadWaiting = false;
      final shown = state.value;
      // Rows that arrived by themselves do not move the next page, but they are on screen too.
      return _readRows(max(pageSize, max(shown?.nextStart ?? 0, shown?.items.length ?? 0)), running);
    });
  }

  Future<Failure?> _start() {
    _running.cancel();
    _running = RequestCancellation();
    _last = null;
    _isRereadWaiting = false;
    return _inTurn((running) => _readRows(pageSize, running));
  }

  /// Runs [read] after everything that was asked before it, unless the list was started again by then.
  Future<R?> _inTurn<R>(Future<R?> Function(RequestCancellation running) read) async {
    final running = _running;
    final before = _last;
    final done = Completer<void>();
    _last = done.future;
    try {
      if (before != null) {
        await before;
        if (_isOver(running)) return null;
      }
      return await read(running);
    } finally {
      done.complete();
      if (identical(_last, done.future)) _last = null;
    }
  }

  /// Reads the first [count] rows, in as many pages as that takes, and puts them in the place of the rows on screen.
  Future<Failure?> _readRows(int count, RequestCancellation running) async {
    final rows = <Object, T>{};
    var start = 0;
    try {
      while (true) {
        final edits = _edits;
        final limit = min(maxPageSize, count - start);
        final page = await _read(start, limit, running);
        if (_isOver(running)) return null;
        if (start > 0 && edits != _edits) {
          // The pages before this one do not know what has changed since.
          rows.clear();
          start = 0;
          continue;
        }
        for (final item in page.items) {
          rows.putIfAbsent(idOf(item), () => item);
        }
        final next = page.nextStart ?? start + page.items.length;
        if (start + limit < count && next > start && next < page.total) {
          start = next;
          continue;
        }
        state = AsyncData(
          PagedState(
            items: List.unmodifiable(rows.values),
            total: start > 0 && page.isEnd ? start : page.total,
            nextStart: next,
            // Whoever waits for the next page goes on from here.
            isLoadingMore: state.value?.isLoadingMore ?? false,
          ),
        );
        return null;
      }
    } on CancelledFailure {
      return null;
    } on Failure catch (failure, stack) {
      // While another read waits, that one decides.
      if (!_isOver(running) && !state.hasValue && !_isRereadWaiting) state = AsyncError(failure, stack);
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
    state = AsyncData(current._next(isLoading: true));
    await _inTurn<void>((running) async {
      // The rows may have been read again since, or edited.
      final asked = state.requireValue;
      if (!asked.hasMore) {
        state = AsyncData(asked._next());
        return;
      }
      try {
        final page = await _read(asked.nextStart, pageSize, running);
        if (_isOver(running)) return;
        final before = state.requireValue;
        final known = before.items.map(idOf).toSet();
        state = AsyncData(
          PagedState(
            items: List.unmodifiable([
              ...before.items,
              for (final item in page.items)
                if (known.add(idOf(item))) item,
            ]),
            total: page.isEnd ? before.nextStart : page.total,
            nextStart: page.nextStart ?? before.nextStart + page.items.length,
          ),
        );
      } on Failure catch (failure) {
        if (_isOver(running)) return;
        state = AsyncData(state.requireValue._next(failure: failure is CancelledFailure ? null : failure));
      }
    });
  }

  /// Changes the rows on screen (a live event, an action's answer) without a request. Rows that [edit] adds or leaves out
  /// were added or removed at the API too, so the total and the next page follow.
  @protected
  void editItems(List<T> Function(List<T> items) edit) {
    final current = state.value;
    if (current == null) return;
    _edits++;
    state = AsyncData(current._edited(edit(current.items)));
  }
}
