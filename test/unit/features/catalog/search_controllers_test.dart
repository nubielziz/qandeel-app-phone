import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/application/search_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'catalog_fixtures.dart';

const _route = '/store/v1/search/suggest';
const _delay = Duration(milliseconds: 150);

/// The answer to one text: its only completion says which text it was.
FakeReply _answer(String q, {String engine = 'typesense', List<String> popular = const []}) => FakeReply(200, {
  ...contractRoute('GET', _route).example! as Map<String, dynamic>,
  'q': q,
  'engine': engine,
  'ghost': null,
  'completions': [
    {'text': '$q completed', 'kind': 'title'},
  ],
  'popular': popular,
});

FakeReply _echo(SentRequest request) => _answer(request.query['q']?.single ?? '', popular: ['icloud', 'frp']);

void main() {
  /// Runs [body] with a suggestions box that is on screen and a shop whose settings are read.
  void withBox(void Function(FakeAsync time, TestApp app, SuggestionsController box) body) {
    fakeAsync((time) {
      final app = catalogApp();
      app.watch(suggestionsProvider);
      time.elapse(Duration.zero);
      body(time, app, app.container.read(suggestionsProvider.notifier));
    });
  }

  List<String> asked(TestApp app) => [for (final sent in app.api.sent('GET', _route)) sent.query['q']?.single ?? ''];

  List<String> offered(TestApp app) => app.container.read(searchOptionsProvider).completions;

  void ask(FakeAsync time, SuggestionsController box, String text) {
    box.type(text);
    time.elapse(_delay);
  }

  test('asks once, 150 ms after the last key, in the chosen currency', () {
    withBox((time, app, box) {
      app.api.on('GET', _route, _echo);
      app.watch(searchOptionsProvider);
      for (final text in ['s', 'sa', 'sam']) {
        box.type(text);
        time.elapse(const Duration(milliseconds: 100));
      }
      expect(app.api.sent('GET', _route), isEmpty);
      time.elapse(const Duration(milliseconds: 50));
      expect(app.api.sent('GET', _route).single.query, {
        'q': ['sam'],
        'currency': ['USD'],
      });
      expect(offered(app), ['sam completed']);
    });
  });

  test('only the newest text\'s answer is shown', () {
    withBox((time, app, box) {
      app.watch(searchOptionsProvider);
      final late = Completer<FakeReply>();
      app.api.on('GET', _route, (_) => late.future);
      app.api.on('GET', _route, _echo);
      ask(time, box, 'sam');
      ask(time, box, 'sams');
      expect(asked(app), ['sam', 'sams']);
      late.complete(_answer('sam'));
      time.elapse(Duration.zero);
      expect(offered(app), ['sams completed']);
      expect(app.container.read(suggestionsProvider).answerFor, 'sams');
    });
  });

  test('answers a text asked before at once, by currency', () {
    withBox((time, app, box) {
      app.api.on('GET', _route, _echo);
      app.watch(searchOptionsProvider);
      box.open('icl');
      time.elapse(Duration.zero);
      ask(time, box, 'iclo');
      box.type('ICL');
      expect(offered(app), ['icl completed']);
      time.elapse(_delay);
      expect(asked(app), ['icl', 'iclo']);

      app.container.read(currencyProvider.notifier).follow('GBP').ignore();
      time.elapse(Duration.zero);
      ask(time, box, 'icl');
      expect(app.api.sent('GET', _route).last.query['currency'], ['GBP']);
      expect(asked(app), hasLength(3));
    });
  });

  test('keeps the last 30 answers', () {
    withBox((time, app, box) {
      app.api.on('GET', _route, _echo);
      for (var i = 0; i <= 30; i++) {
        box.open('q$i');
        time.elapse(Duration.zero);
      }
      box.open('q30');
      time.elapse(Duration.zero);
      expect(asked(app), hasLength(31));
      box.open('q0');
      time.elapse(Duration.zero);
      expect(asked(app), hasLength(32));
    });
  });

  test('shows an answer of the fallback but asks again', () {
    withBox((time, app, box) {
      app.watch(searchOptionsProvider);
      app.api.on('GET', _route, (_) => _answer('icl', engine: 'fallback'));
      box.open('icl');
      time.elapse(Duration.zero);
      expect(offered(app), ['icl completed']);
      box.open('icl');
      time.elapse(Duration.zero);
      expect(asked(app), hasLength(2));
    });
  });

  test('stops asking after two failures in a row until the box is opened again', () {
    withBox((time, app, box) {
      app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
      app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
      app.api.on('GET', _route, _echo);
      ask(time, box, 'a');
      ask(time, box, 'ab');
      ask(time, box, 'abc');
      expect(asked(app), ['a', 'ab']);
      box.open('abc');
      time.elapse(Duration.zero);
      expect(asked(app), ['a', 'ab', 'abc']);
    });
  });

  test('a success starts the count of failures again, and a cancelled request is none', () {
    withBox((time, app, box) {
      final late = Completer<FakeReply>();
      app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
      app.api.on('GET', _route, _echo);
      app.api.on('GET', _route, (_) => late.future);
      app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
      app.api.on('GET', _route, _echo);
      for (final text in ['a', 'ab', 'abc', 'abcd', 'abcde']) {
        ask(time, box, text);
      }
      expect(asked(app), ['a', 'ab', 'abc', 'abcd', 'abcde']);
    });
  });

  test('an empty box asks at once for the popular searches', () {
    withBox((time, app, box) {
      app.api.on('GET', _route, _echo);
      app.watch(searchOptionsProvider);
      box.type('  ');
      time.elapse(Duration.zero);
      expect(app.api.sent('GET', _route).single.uri.queryParameters['q'], '');
      box.open('');
      time.elapse(Duration.zero);
      expect(asked(app), hasLength(1));
      expect(app.container.read(searchOptionsProvider).popular, ['icloud', 'frp']);
    });
  });

  test('a chosen search is kept and nothing more is asked for it', () {
    withBox((time, app, box) {
      app.api.on('GET', _route, _echo);
      app.watch(recentSearchesProvider);
      box.type('samsung frp');
      box.submit('samsung frp').ignore();
      time.elapse(_delay);
      expect(app.api.sent('GET', _route), isEmpty);
      expect(app.container.read(recentSearchesProvider).value, ['samsung frp']);
    });
  });

  test('a box that left the screen cancels its request', () {
    fakeAsync((time) {
      final app = catalogApp();
      final box = app.container.listen(suggestionsProvider, (_, _) {});
      time.elapse(Duration.zero);
      app.container.read(suggestionsProvider.notifier).type('sam');
      box.close();
      time.elapse(_delay);
      expect(app.api.sent('GET', _route), isEmpty);
    });
  });

  group('recent searches', () {
    late TestApp app;

    setUp(() => app = catalogApp());

    Future<List<String>> kept() => app.container.read(recentSearchesProvider.future);

    RecentSearchesController recent() => app.container.read(recentSearchesProvider.notifier);

    test('are saved on the device, newest first, and never a number that names a person', () async {
      app.watch(recentSearchesProvider);
      await Future.wait([recent().add('icloud'), recent().add('frp')]);
      await recent().add('490154203237518');
      expect(await kept(), ['frp', 'icloud']);
      expect(await app.jsonStore.read('preference.recentSearches'), ['frp', 'icloud']);
    });

    test('are forgotten by clear', () async {
      app.watch(recentSearchesProvider);
      await recent().add('icloud');
      await recent().clear();
      expect(await kept(), isEmpty);
      expect(await app.jsonStore.read('preference.recentSearches'), isNull);
    });

    test('are read at the start, and a damaged value is an empty list', () async {
      await app.jsonStore.write('preference.recentSearches', ['frp']);
      app.watch(recentSearchesProvider);
      expect(await kept(), ['frp']);
      final damaged = catalogApp();
      await damaged.jsonStore.write('preference.recentSearches', {'a': 1});
      damaged.watch(recentSearchesProvider);
      expect(await damaged.container.read(recentSearchesProvider.future), isEmpty);
    });

    test('stay after a sign-out', () async {
      app.watch(recentSearchesProvider);
      await recent().add('frp');
      app.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
      await app.signIn(AccountFamily.store);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      expect(await kept(), ['frp']);
    });
  });

  test('a search that found nothing gets the popular ones, and none when the read fails', () async {
    final app = catalogApp()..api.on('GET', _route, _echo);
    app.watch(popularSearchesProvider);
    expect(await app.container.read(popularSearchesProvider.future), ['icloud', 'frp']);

    final down = catalogApp()..api.problem('GET', _route, 500, 'INTERNAL_ERROR');
    down.watch(popularSearchesProvider);
    expect(await down.container.read(popularSearchesProvider.future), isEmpty);
  });
}
