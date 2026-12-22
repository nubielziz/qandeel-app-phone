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
  int get maxPageSize => 7;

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

  test('a page that is asked for during a refresh is the next one of the new list', () async {
    fetch = (start, limit, _) async => slice([1, 2, 3, 4, 5, 6, 7, 8, 9], start, limit);
    await pumpEventQueue();
    await list().loadMore();
    final first = Completer<Page<int>>();
    final starts = <int>[];
    fetch = (start, limit, _) {
      starts.add(start);
      return start == 0 ? first.future : Future.value(slice([1, 2, 3, 4, 5, 6, 7, 8, 9], start, limit));
    };
    final refreshed = list().refresh();
    final more = list().loadMore();
    await pumpEventQueue();
    expect(starts, [0]);
    first.complete(const Page(items: [1, 2, 3], total: 9));
    await refreshed;
    await more;
    expect(starts, [0, 3]);
    expect(state().items, [1, 2, 3, 4, 5, 6]);
    expect((state().nextStart, state().isLoadingMore), (6, false));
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

  group('reading the rows on screen again', () {
    /// What the API holds, and the reads it got.
    late List<int> all;
    late List<(int, int)> reads;

    /// The answers wait here while [isHeld].
    late List<Completer<void>> held;
    late bool isHeld;

    setUp(() async {
      all = [for (var i = 1; i <= 12; i++) i];
      reads = [];
      held = [];
      isHeld = false;
      fetch = (start, limit, _) async {
        reads.add((start, limit));
        final page = slice(all, start, limit);
        if (isHeld) await (held..add(Completer())).last.future;
        return page;
      };
      await pumpEventQueue();
      await list().loadMore();
      reads.clear();
    });

    test('keeps every page that is on screen', () async {
      all = [0, ...all];
      await list().reread();
      expect(reads, [(0, 6)]);
      expect(state().items, [0, 1, 2, 3, 4, 5]);
      expect((state().total, state().nextStart), (13, 6));
      await list().loadMore();
      expect(state().items, [0, 1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('keeps as many rows as arrived by themselves too', () async {
      all = [-1, 0, ...all];
      list().edit((items) => [-1, 0, ...items]);
      await list().reread();
      expect(reads, [(0, 7), (7, 1)]);
      expect(state().items, [-1, 0, 1, 2, 3, 4, 5, 6]);
      await list().loadMore();
      expect(state().items, [-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
    });

    test('ends at an empty piece, whatever total comes with it', () async {
      all = [for (var i = 1; i <= 15; i++) i];
      while (state().hasMore) {
        await list().loadMore();
      }
      expect(state().items, hasLength(15));
      reads.clear();
      fetch = (start, limit, _) async {
        reads.add((start, limit));
        return start == 0 ? slice(all, 0, limit) : const Page(items: [], total: 15);
      };
      await list().reread();
      expect(reads, [(0, 7), (7, 7)]);
      expect(state().items, [1, 2, 3, 4, 5, 6, 7]);
      expect((state().total, state().hasMore), (7, false));
    });

    test('asks in pieces for more rows than the API gives at once', () async {
      await list().loadMore();
      reads.clear();
      all = [0, ...all];
      await list().reread();
      expect(reads, [(0, 7), (7, 2)]);
      expect(state().items, [0, 1, 2, 3, 4, 5, 6, 7, 8]);
      expect((state().total, state().nextStart), (13, 9));
    });

    test('starts again when the rows were edited between two pieces', () async {
      await list().loadMore();
      reads.clear();
      isHeld = true;
      final done = list().reread();
      held.single.complete();
      await pumpEventQueue();
      list().edit((items) => [0, ...items]);
      all = [0, ...all];
      isHeld = false;
      held.last.complete();
      await done;
      expect(reads, [(0, 7), (7, 2), (0, 7), (7, 2)]);
      expect(state().items, [0, 1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('follows a list that got shorter, and one that is empty now', () async {
      all = [1, 2, 3, 4];
      await list().reread();
      expect(state().items, [1, 2, 3, 4]);
      expect(state().hasMore, isFalse);
      all = [];
      await list().reread();
      expect(state().isEmpty, isTrue);
      expect(state().hasMore, isFalse);
      all = [7];
      await list().reread();
      expect(state().items, [7]);
    });

    test('runs once at a time, and once more for all who asked meanwhile', () async {
      isHeld = true;
      final first = list().reread();
      all = [0, ...all];
      for (var i = 0; i < 5; i++) {
        unawaited(list().reread());
      }
      await pumpEventQueue();
      expect(reads, hasLength(1));
      isHeld = false;
      held.single.complete();
      await first;
      await pumpEventQueue();
      expect(reads, [(0, 6), (0, 6)]);
      expect(state().items.first, 0);
    });

    test('a page that is asked for meanwhile waits, so that no row is missing', () async {
      isHeld = true;
      final again = list().reread();
      final more = list().loadMore();
      await pumpEventQueue();
      expect(reads, [(0, 6)]);
      expect(state().isLoadingMore, isTrue);
      isHeld = false;
      held.single.complete();
      await again;
      expect(state().isLoadingMore, isTrue, reason: 'its page is on the way');
      await more;
      expect(reads, [(0, 6), (6, 3)]);
      expect(state().items, [1, 2, 3, 4, 5, 6, 7, 8, 9]);
      expect(state().isLoadingMore, isFalse);
    });

    test('a page that is asked for meanwhile is not read when the list ends now', () async {
      isHeld = true;
      all = [1, 2, 3, 4, 5, 6];
      final again = list().reread();
      final more = list().loadMore();
      isHeld = false;
      held.single.complete();
      await again;
      await more;
      expect(reads, [(0, 6)]);
      expect(state().items, all);
      expect(state().isLoadingMore, isFalse);
    });

    test('waits for a page that is loading', () async {
      isHeld = true;
      final more = list().loadMore();
      final again = list().reread();
      await pumpEventQueue();
      expect(reads, [(6, 3)]);
      isHeld = false;
      held.single.complete();
      await more;
      await again;
      expect(reads, [(6, 3), (0, 7), (7, 2)]);
      expect(state().items, hasLength(9));
    });

    test('a failure keeps the rows, and the next one works', () async {
      final working = fetch;
      fetch = (_, _, _) async => throw const NetworkFailure();
      await list().reread();
      expect(state().items, [1, 2, 3, 4, 5, 6]);
      fetch = working;
      all = [0, ...all];
      await list().reread();
      expect(state().items.first, 0);
    });

    test('a refresh takes its place: its late answer changes nothing', () async {
      isHeld = true;
      final again = list().reread();
      unawaited(list().reread());
      isHeld = false;
      all = [21, 22, 23, 24];
      await list().refresh();
      held.single.complete();
      await again;
      await pumpEventQueue();
      expect(reads, [(0, 6), (0, 3)]);
      expect(state().items, [21, 22, 23]);
      // The list goes on as ever.
      await list().reread();
      expect(reads, hasLength(3));
    });

    test('ends with the filter it belongs to', () async {
      isHeld = true;
      unawaited(list().reread());
      unawaited(list().reread());
      isHeld = false;
      container.read(_filterProvider.notifier).change('odd');
      // Both happen in one turn: `build` has not run again when the answer is there.
      held.single.complete();
      await pumpEventQueue();
      expect(reads, [(0, 6), (0, 3)]);
      expect(state().items, [1, 2, 3]);
      container.read(_filterProvider.notifier).change(null);
      await list().reread();
      expect(container.read(provider).value, isNull);
      expect(reads, hasLength(2));
    });

    group('while the first page loads', () {
      setUp(() {
        isHeld = true;
        container.invalidate(provider);
        container.read(provider);
      });

      test('comes after it: events that never stop do not keep the list away', () async {
        unawaited(list().reread());
        all = [0, ...all];
        held.single.complete();
        await pumpEventQueue();
        expect(state().items, [1, 2, 3]);
        held.last.complete();
        await pumpEventQueue();
        expect(state().items, [0, 1, 2]);
        expect(reads, [(0, 3), (0, 3)]);
      });

      test('decides when that page fails', () async {
        final seen = <AsyncValue<PagedState<int>>>[];
        container.listen(provider, (_, next) => seen.add(next));
        unawaited(list().reread());
        isHeld = false;
        held.single.completeError(const NetworkFailure());
        await pumpEventQueue();
        expect(seen.where((value) => value.hasError), isEmpty);
        expect(state().items, [1, 2, 3]);
      });

      test('shows its own failure when both fail', () async {
        unawaited(list().reread());
        held.single.completeError(const NetworkFailure());
        await pumpEventQueue();
        held.last.completeError(const NetworkFailure());
        await pumpEventQueue();
        expect(container.read(provider).error, isA<NetworkFailure>());
      });
    });

    test('does nothing for a list that is gone', () async {
      final gone = list();
      container.dispose();
      await gone.reread();
      expect(reads, isEmpty);
    });
  });
}
