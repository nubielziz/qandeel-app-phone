import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';

/// The filter of the list; null while nobody is signed in.
final class _Filter extends Notifier<String?> {
  @override
  String? build() => 'all';

  void change(String? filter) => state = filter;
}

final _filterProvider = NotifierProvider<_Filter, String?>(_Filter.new);

/// What the app's lists watch is worked out from something else too: they follow a change when they run again, not at once.
final _wordProvider = Provider<String?>((ref) => ref.watch(_filterProvider));

class Numbers extends PagedNotifier<int> {
  Numbers(this.read);

  final ReadPage<int> Function() read;

  @override
  int get pageSize => 3;

  @override
  ReadPage<int> source() {
    if (ref.watch(_wordProvider) == null) throw const ApiFailure(status: 401, code: ApiCodes.unauthorized);
    return (start, limit, cancellation) => read()(start, limit, cancellation);
  }

  @override
  Object idOf(int item) => item;

  void edit(List<int> Function(List<int> items) change) => editItems(change);
}

void main() {
  late ReadPage<int> fetch;
  late ProviderContainer container;
  late NotifierProvider<Numbers, AsyncValue<PagedState<int>>> provider;

  Page<int> slice(List<int> all, int start, int limit) =>
      Page(items: all.skip(start).take(limit).toList(), total: all.length);

  setUp(() {
    fetch = (start, limit, _) async => slice([1, 2, 3, 4, 5], start, limit);
    provider = NotifierProvider(() => Numbers(() => fetch));
    container = ProviderContainer.test(retry: (_, _) => null)..listen(provider, (_, _) {});
  });

  PagedState<int> state() => container.read(provider).value!;
  Numbers list() => container.read(provider.notifier);

  test('loads page by page until the end', () async {
    await pumpEventQueue();
    expect(state().hasMore, isTrue);
    await list().loadMore();
    expect(state().items, [1, 2, 3, 4, 5]);
    expect(state().hasMore, isFalse);
    await list().loadMore();
    expect(state().items, hasLength(5));
  });

  test('a list that says where its next page starts may send short and empty pages', () async {
    final starts = <int>[];
    fetch = (start, limit, _) async {
      starts.add(start);
      return switch (start) {
        0 => const Page(items: [1, 2], total: 8, nextStart: 3),
        3 => const Page(items: [], total: 8, nextStart: 6),
        _ => const Page(items: [7], total: 8, nextStart: 8),
      };
    };
    await list().refresh();
    await list().loadMore();
    expect(state().hasMore, isTrue, reason: 'the empty page is not the end');
    await list().loadMore();
    expect(state().items, [1, 2, 7]);
    expect(state().total, 8);
    expect(state().hasMore, isFalse);
    expect(starts, [0, 3, 6]);
  });

  test('shows a row once when rows moved to the next page', () async {
    await pumpEventQueue();
    fetch = (start, limit, _) async => slice([0, 1, 2, 3, 4, 5], start, limit);
    await list().loadMore();
    expect(state().items, [1, 2, 3, 4, 5]);
  });

  test('never loads two pages at once', () async {
    await pumpEventQueue();
    var calls = 0;
    fetch = (start, limit, _) async {
      calls++;
      return slice([1, 2, 3, 4, 5], start, limit);
    };
    await Future.wait([list().loadMore(), list().loadMore()]);
    expect(calls, 1);
  });

  test('keeps the rows when the next page fails, and tries again', () async {
    await pumpEventQueue();
    final working = fetch;
    fetch = (_, _, _) async => throw const NetworkFailure();
    await list().loadMore();
    expect(state().items, [1, 2, 3]);
    expect(state().loadMoreFailure, isA<NetworkFailure>());
    fetch = working;
    await list().loadMore();
    expect(state().items, hasLength(5));
    expect(state().loadMoreFailure, isNull);
  });

  test('a refresh cancels a running page, and its late answer changes nothing', () async {
    await pumpEventQueue();
    final late = Completer<Page<int>>();
    late RequestCancellation cancelled;
    fetch = (start, limit, cancellation) {
      if (start == 0) return Future.value(slice([9], 0, limit));
      cancelled = cancellation;
      return late.future;
    };
    final more = list().loadMore();
    await list().refresh();
    expect(cancelled.isCancelled, isTrue);
    late.complete(const Page(items: [4, 5], total: 5));
    await more;
    expect(state().items, [9]);
    expect(state().isLoadingMore, isFalse);
  });

  test('a failed refresh keeps the rows and tells why', () async {
    await pumpEventQueue();
    fetch = (_, _, _) async => throw const NetworkFailure();
    expect(await list().refresh(), isA<NetworkFailure>());
    expect(state().items, [1, 2, 3]);
  });

  test('a failed refresh stops a running page, and the next try reads the same rows', () async {
    await pumpEventQueue();
    final working = fetch;
    fetch = (start, _, cancellation) {
      if (start == 0) throw const NetworkFailure();
      final page = Completer<Page<int>>();
      cancellation.onCancel(() => page.completeError(const CancelledFailure()));
      return page.future;
    };
    final more = list().loadMore();
    await list().refresh();
    await more;
    expect(state().isLoadingMore, isFalse);
    fetch = working;
    await list().loadMore();
    expect(state().items, [1, 2, 3, 4, 5]);
  });

  test('a page that was asked during a refresh does not land on the new list', () async {
    fetch = (start, limit, _) async => slice([1, 2, 3, 4, 5, 6, 7, 8, 9], start, limit);
    await pumpEventQueue();
    await list().loadMore();
    final first = Completer<Page<int>>();
    final third = Completer<Page<int>>();
    fetch = (start, _, _) => start == 0 ? first.future : third.future;
    final refreshed = list().refresh();
    final more = list().loadMore();
    first.complete(const Page(items: [1, 2, 3], total: 9));
    await refreshed;
    third.complete(const Page(items: [7, 8, 9], total: 9));
    await more;
    expect(state().items, [1, 2, 3]);
    expect((state().nextStart, state().isLoadingMore), (3, false));
  });

  test('a refresh while the first page loads takes its place and never shows a failure', () async {
    final seen = <AsyncValue<PagedState<int>>>[];
    fetch = (_, _, cancellation) {
      final first = Completer<Page<int>>();
      cancellation.onCancel(() => first.completeError(const CancelledFailure()));
      return first.future;
    };
    container
      ..invalidate(provider)
      ..listen(provider, (_, next) => seen.add(next));
    await pumpEventQueue();
    fetch = (start, limit, _) async => slice([7, 8], start, limit);
    expect(await list().refresh(), isNull);
    await pumpEventQueue();
    expect(seen.where((value) => value.hasError), isEmpty);
    expect(state().items, [7, 8]);
  });

  test('another filter starts empty, and a sign-out leaves no row behind', () async {
    await pumpEventQueue();
    container.read(_filterProvider.notifier).change('odd');
    expect(container.read(provider), const AsyncLoading<PagedState<int>>());
    await pumpEventQueue();
    expect(state().items, [1, 2, 3]);
    container.read(_filterProvider.notifier).change(null);
    expect(
      container.read(provider),
      isA<AsyncError<PagedState<int>>>().having((state) => state.value, 'value', isNull),
    );
  });

  test('an answer that comes before the new filter was followed is not of the new list', () async {
    final answers = <Completer<Page<int>>>[];
    fetch = (_, _, _) => (answers..add(Completer())).last.future;
    container.read(_filterProvider.notifier).change('odd');
    container.read(provider);
    // Both happen in one turn: `build` has not run again when the answer is there.
    container.read(_filterProvider.notifier).change('even');
    answers.single.completeError(const NetworkFailure());
    await pumpEventQueue();
    expect(container.read(provider), const AsyncLoading<PagedState<int>>());

    answers.last.complete(slice([1, 2, 3, 4, 5], 0, 3));
    await pumpEventQueue();
    unawaited(list().loadMore());
    container.read(_filterProvider.notifier).change('odd');
    answers.last.complete(slice([1, 2, 3, 4, 5], 3, 3));
    await pumpEventQueue();
    expect(container.read(provider), const AsyncLoading<PagedState<int>>());
  });

  test('the next page follows rows that left the list', () async {
    await pumpEventQueue();
    list().edit(
      (items) => [
        for (final item in items)
          if (item != 2) item,
      ],
    );
    expect((state().total, state().nextStart), (4, 2));
    fetch = (start, limit, _) async => slice([1, 3, 4, 5], start, limit);
    await list().loadMore();
    expect(state().items, [1, 3, 4, 5]);
    expect(state().hasMore, isFalse);
  });

  test('a new row on top never makes the next page skip one', () async {
    await pumpEventQueue();
    list().edit((items) => [0, ...items]);
    expect(state().items, [0, 1, 2, 3]);
    expect(state().total, 6);
    fetch = (start, limit, _) async => slice([0, 1, 2, 3, 4, 5], start, limit);
    await list().loadMore();
    expect(state().items, [0, 1, 2, 3, 4, 5]);
    list().edit((items) => [-1, ...items]);
    expect(state().hasMore, isFalse);
  });
}
