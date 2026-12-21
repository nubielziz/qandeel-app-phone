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

  PagedState<T> _settled() => PagedState(items: items, total: total, nextStart: nextStart);

  PagedState<T> withItems(List<T> items, {int? total}) => PagedState(
    items: List.unmodifiable(items),
    total: total ?? this.total,
    nextStart: nextStart,
    isLoadingMore: isLoadingMore,
    loadMoreFailure: loadMoreFailure,
  );
}

/// A list that loads page by page. Subclasses say how to fetch and how to name a row; `build` calls [loadFirst].
///
/// Every reload cancels what was running, so an old answer never lands on a new list.
abstract class PagedNotifier<T> extends AsyncNotifier<PagedState<T>> {
  RequestCancellation _running = RequestCancellation();

  int get pageSize => 25;

  /// The rows from [start], at most [limit].
  Future<Page<T>> fetch(int start, int limit, RequestCancellation cancellation);

  /// What makes a row unique. A row that moved to the next page while the person scrolled is shown once.
  Object idOf(T item);

  /// The first page. Call it from `build`, after watching everything the list depends on.
  Future<PagedState<T>> loadFirst() async {
    final cancellation = _restart();
    ref.onDispose(cancellation.cancel);
    return _first(cancellation);
  }

  /// Loads the first page again and keeps the rows on screen until it is there. A failure keeps them too, and is returned.
  Future<Failure?> refresh() async {
    final cancellation = _restart();
    try {
      final next = await _first(cancellation);
      if (ref.mounted && !cancellation.isCancelled) state = AsyncData(next);
      return null;
    } on CancelledFailure {
      return null;
    } on Failure catch (failure, stack) {
      if (ref.mounted && !cancellation.isCancelled) {
        final current = state.value;
        // A "load more" that this refresh cancelled must not leave its spinner behind.
        state = current == null ? AsyncError(failure, stack) : AsyncData(current._settled());
      }
      return failure;
    }
  }

  /// Loads the next page. Does nothing while a page is loading, at the end, or before the first page.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.isLoadingMore || !current.hasMore || state.isLoading) return;
    final cancellation = _running;
    state = AsyncData(
      PagedState(items: current.items, total: current.total, nextStart: current.nextStart, isLoadingMore: true),
    );
    try {
      final page = await fetch(current.nextStart, pageSize, cancellation);
      final latest = _latest(cancellation);
      if (latest == null) return;
      final known = latest.items.map(idOf).toSet();
      state = AsyncData(
        PagedState(
          items: List.unmodifiable([
            ...latest.items,
            for (final item in page.items)
              if (known.add(idOf(item))) item,
          ]),
          // An empty page means the list got shorter meanwhile: this is the end, whatever the total says.
          total: page.items.isEmpty ? latest.nextStart : page.total,
          nextStart: latest.nextStart + page.items.length,
        ),
      );
    } on Failure catch (failure) {
      final latest = _latest(cancellation);
      if (latest == null) return;
      state = AsyncData(
        PagedState(
          items: latest.items,
          total: latest.total,
          nextStart: latest.nextStart,
          loadMoreFailure: failure is CancelledFailure ? null : failure,
        ),
      );
    }
  }

  /// Changes the rows on screen (a live event, an action's answer) without a request.
  @protected
  void editItems(List<T> Function(List<T> items) edit, {int Function(int total)? total}) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.withItems(edit(current.items), total: total?.call(current.total)));
  }

  /// Puts the new version of a row in the place of the old one. A row that is not on screen is ignored.
  @protected
  void replaceItem(T item) => editItems((items) => [for (final old in items) idOf(old) == idOf(item) ? item : old]);

  PagedState<T>? _latest(RequestCancellation cancellation) =>
      ref.mounted && !cancellation.isCancelled && identical(cancellation, _running) ? state.value : null;

  RequestCancellation _restart() {
    _running.cancel();
    return _running = RequestCancellation();
  }

  Future<PagedState<T>> _first(RequestCancellation cancellation) async {
    final page = await fetch(0, pageSize, cancellation);
    return PagedState(items: List.unmodifiable(page.items), total: page.total, nextStart: page.items.length);
  }
}
