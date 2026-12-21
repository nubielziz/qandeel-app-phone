import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';

typedef Fetch = Future<Page<int>> Function(int start, int limit, RequestCancellation cancellation);

class Numbers extends PagedNotifier<int> {
  Numbers(this.source);

  final Fetch Function() source;

  @override
  int get pageSize => 3;

  @override
  Future<PagedState<int>> build() => loadFirst();

  @override
  Future<Page<int>> fetch(int start, int limit, RequestCancellation cancellation) =>
      source()(start, limit, cancellation);

  @override
  Object idOf(int item) => item;
}

void main() {
  late Fetch fetch;
  late ProviderContainer container;
  late AsyncNotifierProvider<Numbers, PagedState<int>> provider;

  Page<int> slice(List<int> all, int start, int limit) =>
      Page(items: all.skip(start).take(limit).toList(), total: all.length);

  setUp(() {
    fetch = (start, limit, _) async => slice([1, 2, 3, 4, 5], start, limit);
    provider = AsyncNotifierProvider(() => Numbers(() => fetch));
    container = ProviderContainer.test(retry: (_, _) => null)..listen(provider, (_, _) {});
  });

  PagedState<int> state() => container.read(provider).value!;
  Numbers list() => container.read(provider.notifier);

  test('loads page by page until the end', () async {
    await container.read(provider.future);
    expect(state().hasMore, isTrue);
    await list().loadMore();
    expect(state().items, [1, 2, 3, 4, 5]);
    expect(state().hasMore, isFalse);
    await list().loadMore();
    expect(state().items, hasLength(5));
  });

  test('shows a row once when rows moved to the next page', () async {
    await container.read(provider.future);
    fetch = (start, limit, _) async => slice([0, 1, 2, 3, 4, 5], start, limit);
    await list().loadMore();
    expect(state().items, [1, 2, 3, 4, 5]);
  });

  test('never loads two pages at once', () async {
    await container.read(provider.future);
    var calls = 0;
    fetch = (start, limit, _) async {
      calls++;
      return slice([1, 2, 3, 4, 5], start, limit);
    };
    await Future.wait([list().loadMore(), list().loadMore()]);
    expect(calls, 1);
  });

  test('keeps the rows when the next page fails, and tries again', () async {
    await container.read(provider.future);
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
    await container.read(provider.future);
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
    await container.read(provider.future);
    fetch = (_, _, _) async => throw const NetworkFailure();
    expect(await list().refresh(), isA<NetworkFailure>());
    expect(state().items, [1, 2, 3]);
  });
}
