import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:material_ui/material_ui.dart';

import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

const _failure = ApiFailure(status: 500, code: 'INTERNAL_ERROR', requestId: '7f3a-19c2');

PagedState<int> _list(int count, {int total = 100, bool loading = false, Failure? failure}) => PagedState(
  items: List.generate(count, (index) => index),
  total: total,
  nextStart: count,
  isLoadingMore: loading,
  loadMoreFailure: failure,
);

void main() {
  setUpAll(loadAppFont);

  group('an answer of the API', () {
    late ValueNotifier<AsyncValue<String>> answer;
    setUp(() => answer = ValueNotifier(const AsyncLoading()));

    Widget page({FutureOr<void> Function()? retry, Widget Function(Object failure)? failure}) => partsPage([
      changing(
        answer,
        (value) =>
            Loaded(value, waiting: const Text('grey'), onRetry: retry ?? () {}, failure: failure, builder: Text.new),
      ),
    ]);

    testScreen('that comes at once shows no grey shapes', (screen) async {
      await screen.tester.pumpWidget(const SizedBox());
      final fast = Completer<void>();
      await screen.show(const SizedBox());
      await screen.tester.pumpWidget(const SizedBox());
      unawaited(fast.future.then((_) => answer.value = const AsyncData('content')));
      await screen.tester.pumpWidget(themed(page()));
      await screen.tester.pump(const Duration(milliseconds: 150));
      double greyOf() => screen.tester
          .widget<AnimatedOpacity>(find.ancestor(of: find.text('grey'), matching: find.byType(AnimatedOpacity)))
          .opacity;
      expect(greyOf(), 0);
      await screen.tester.pump(const Duration(milliseconds: 100));
      expect(greyOf(), 1, reason: 'after the patience of a person');
      fast.complete();
      await screen.pass();
      expect(find.text('content'), findsOneWidget);
      expect(find.text('grey'), findsNothing);
    });

    testScreen('stays on screen while and after it is read again', (screen) async {
      answer.value = const AsyncData('content');
      await screen.show(page());
      // ignore: invalid_use_of_internal_member, as Riverpod itself makes it for a refresh that fails.
      answer.value = const AsyncError<String>(_failure, StackTrace.empty).copyWithPrevious(answer.value);
      await screen.pass();
      expect(find.text('content'), findsOneWidget);
      expect(find.byType(FailureMessage), findsNothing);
    });

    testScreen('that failed says why, with a button that is busy until there is another one', (screen) async {
      final again = Completer<void>();
      var tries = 0;
      answer.value = const AsyncError(_failure, StackTrace.empty);
      await screen.show(
        page(
          retry: () {
            tries++;
            return again.future;
          },
        ),
      );
      expect(find.text('This did not work'), findsOneWidget);
      expect(find.text('Reference: 7f3a-19c2'), findsOneWidget);
      await screen.tap(find.text('Try again'));
      expect(screen.tester.widget<AppButton>(find.byType(AppButton)).busy, isTrue);
      await screen.tester.tap(find.byType(AppButton), warnIfMissed: false);
      await screen.pass();
      expect(tries, 1);
      again.complete();
      await screen.pass();
      expect(screen.tester.widget<AppButton>(find.byType(AppButton)).busy, isFalse);
      answer.value = const AsyncData('content');
      await screen.pass();
      expect(find.text('content'), findsOneWidget);
      expect(find.byType(FailureMessage), findsNothing);
    });

    testScreen('a retry that is over at once leaves the button as it is', (screen) async {
      var tries = 0;
      answer.value = const AsyncError(NetworkFailure(), StackTrace.empty);
      await screen.show(page(retry: () => tries++));
      expect(find.text('You are offline'), findsOneWidget);
      await screen.tap(find.text('Try again'));
      await screen.tap(find.text('Try again'));
      expect(tries, 2);
    });

    testScreen('the button can take its message with it', (screen) async {
      answer.value = const AsyncError(_failure, StackTrace.empty);
      await screen.show(page(retry: () async => answer.value = const AsyncData('content')));
      await screen.tap(find.text('Try again'));
      await screen.pass();
      expect(find.text('content'), findsOneWidget);
    });

    testScreen('a small part of a page has its own words', (screen) async {
      answer.value = const AsyncError(_failure, StackTrace.empty);
      await screen.show(page(failure: (failure) => Text('small ${(failure as Failure).code}')));
      expect(find.text('small INTERNAL_ERROR'), findsOneWidget);
      expect(find.byType(FailureMessage), findsNothing);
    });

    testScreen('an error that is no failure of the API gets a sentence too', (screen) async {
      answer.value = AsyncError(StateError('details'), StackTrace.empty);
      await screen.show(page());
      expect(find.text('This did not work'), findsOneWidget);
      expect(find.textContaining('details'), findsNothing);
    });

    testScreen('a refresh that fails is told by a notice', (screen) async {
      final felt = recordHaptics(screen.tester);
      Failure? next = const NetworkFailure();
      await screen.show(openerPage((context) => refreshOrTell(context, () async => next)));
      await screen.tap(find.text('Open'));
      expect(find.byType(Notice), findsOneWidget);
      expect(felt, [refused]);
      await screen.pass(5000);
      next = null;
      await screen.tap(find.text('Open'));
      expect(find.byType(Notice), findsNothing);
      expect(felt, hasLength(1));
    });
  });

  group('a list that loads by page', () {
    late ValueNotifier<PagedState<int>> list;
    late int asked;
    setUp(() {
      list = ValueNotifier(_list(25));
      asked = 0;
    });

    Widget page() => Material(
      child: LoadsMore(
        onMore: () => asked++,
        child: changing(
          list,
          (now) => ListView(
            children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [for (var i = 0; i < 30; i++) Text('tab $i  ')],
                ),
              ),
              for (final row in now.items) SizedBox(height: 80, child: Text('row $row')),
              ListEnd(now, onMore: () => asked++),
            ],
          ),
        ),
      ),
    );
    Finder rows() => find.byType(ListView).first;

    Future<void> scroll(LiveScreen screen, double by) async {
      await screen.tester.drag(rows(), Offset(0, -by));
      await screen.pass();
    }

    testScreen('asks for the next page before its end is there', (screen) async {
      await screen.show(page());
      await scroll(screen, 100);
      expect(asked, 0);
      await scroll(screen, 400);
      expect(asked, 1);
      expect(find.byType(ListEnd), findsNothing, reason: 'the end is still far');

      list.value = _list(25, loading: true);
      await scroll(screen, 50);
      list.value = _list(50);
      await screen.pass();
      expect(asked, 1);
      // Flutter counts the new rows from the next move on.
      await scroll(screen, 50);
      expect(asked, 1);
      await scroll(screen, 2000);
      expect(asked, 2);
    });

    testScreen('does not ask again with every move after a failure', (screen) async {
      await screen.show(page());
      await scroll(screen, 2000);
      expect(asked, 1);
      list.value = _list(25, failure: const NetworkFailure());
      await screen.pass();
      await scroll(screen, -100);
      await scroll(screen, 100);
      expect(asked, 1);
      await screen.tap(find.text('Try again'));
      expect(asked, 2);
      // Coming back later is a new try.
      await scroll(screen, -2000);
      await scroll(screen, 2000);
      expect(asked, 3);
    });

    testScreen('is not moved on by a row of tabs in it', (screen) async {
      list.value = _list(3);
      await screen.show(page());
      await screen.tester.drag(find.text('tab 3  '), const Offset(-300, 0));
      await screen.pass();
      expect(asked, 0);
    });

    testScreen('ends with a ring, a button, or nothing', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      final end = ValueNotifier(_list(3));
      await screen.show(partsPage([changing(end, (now) => ListEnd(now, onMore: () => asked++))]));
      await screen.tap(find.text('Show more'));
      expect(asked, 1);
      end.value = _list(3, loading: true);
      await screen.pass();
      expect(find.byType(OrbitSpinner), findsOneWidget);
      expect(spoken(screen.tester), ['Loading more']);
      end.value = _list(3, failure: const NetworkFailure());
      await screen.pass();
      expect(spoken(screen.tester), hasLength(2));
      expect(find.semantics.byLabel(spoken(screen.tester).first), isSemantics(isLiveRegion: true));
      end.value = _list(3, total: 3);
      await screen.pass();
      expect(spoken(screen.tester), isEmpty);
      semantics.dispose();
    });
  });

  screenPictures(
    'parts_failure',
    prepare: (_) async {},
    page: () => partsPage([
      const FailureMessage(_failure, onRetry: _nothing),
      ListEnd(_list(3, failure: const NetworkFailure()), onMore: _nothing),
      ListEnd(_list(3), onMore: _nothing),
      ListEnd(_list(3, loading: true), onMore: _nothing),
    ]),
  );
}

void _nothing() {}
