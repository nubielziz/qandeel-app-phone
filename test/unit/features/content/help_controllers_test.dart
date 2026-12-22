import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/content/application/content_controllers.dart';
import 'package:imei_hub/features/content/domain/help_article.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _config = '/store/v1/config';
const _list = '/store/v1/help';
const _one = '/store/v1/help/{slug}';
const _vote = '/store/v1/help/{slug}/vote';

Map<String, Object?> _article(int id, [String category = 'IMEI']) => {
  ...contractRoute('GET', _one).example! as Map<String, dynamic>,
  'id': id,
  'slug': '$id-question',
  'category': category,
};

FakeReply _rows(List<Map<String, Object?>> rows) => FakeReply(200, rows, {'x-total-count': '${rows.length}'});

final _all = [_article(1, 'Orders'), _article(2, ''), _article(3), _article(4, 'Orders')];

void _settings(TestApp app, {required bool helpCenter}) => app.api.reply('GET', _config, {
  ...contractRoute('GET', _config).example! as Map<String, dynamic>,
  'helpCenter': helpCenter,
});

/// An app whose help centre holds [_all], unless [articles] answers differently.
TestApp _app({bool helpCenter = true, ReplyWith? articles}) {
  final app = TestApp();
  _settings(app, helpCenter: helpCenter);
  app.api.on('GET', _list, articles ?? (_) => _rows(_all));
  return app;
}

/// Opens the help centre, or waits for what the last change of its filter leads to.
Future<Help<HelpCenter>> _center(TestApp app) {
  app.watch(helpCenterProvider);
  return app.container.read(helpCenterProvider.future);
}

Future<HelpCenter> _open(TestApp app) async => (await _center(app) as HelpOn<HelpCenter>).value;

Future<Help<HelpArticle?>> _read(TestApp app, String slug) {
  app.watch(helpArticleProvider(slug));
  return app.container.read(helpArticleProvider(slug).future);
}

List<int> _ids(Iterable<HelpArticle> articles) => [for (final article in articles) article.id];

HelpFilterController _filter(TestApp app) => app.container.read(helpFilterProvider.notifier);

void main() {
  test('the categories come from the articles, in their order, without empty ones', () async {
    final app = _app();
    final center = await _open(app);
    expect(center.categories, ['Orders', 'IMEI']);
    expect(_ids(center.articles), [1, 2, 3, 4]);
    expect(app.api.sent('GET', _list).single.query, {
      '_start': ['0'],
      '_end': ['1000'],
    });

    _filter(app).choose('Orders');
    final orders = await _open(app);
    expect(_ids(orders.articles), [1, 4]);
    expect(orders.categories, ['Orders', 'IMEI']);
    _filter(app).choose(null);
    expect(_ids((await _open(app)).articles), [1, 2, 3, 4]);
    expect(app.api.sent('GET', _list), hasLength(1));
  });

  test('a category holds all its articles, also those far down the list', () async {
    // Article 5 and articles 101 to 120, answered in pages as the API does.
    final many = [for (var id = 1; id <= 120; id++) _article(id, id == 5 || id > 100 ? 'Late' : 'IMEI')];
    final app = _app(
      articles: (request) {
        final end = int.parse(request.query['_end']!.single);
        return FakeReply(200, many.take(end).toList(), {'x-total-count': '${many.length}'});
      },
    );
    await _open(app);
    _filter(app).choose('Late');
    expect((await _open(app)).articles, hasLength(21));
    _filter(app).search('imei');
    expect((await _open(app)).articles, hasLength(21));
  });

  test('a search asks the API, stays inside the chosen category and never reaches the disk', () async {
    final app = _app(
      articles: (request) => _rows(request.query.containsKey('q') ? [_article(3), _article(4, 'Orders')] : _all),
    );
    await _open(app);
    _filter(app).choose('Orders');
    _filter(app).search('  private words  ');
    final found = await _open(app);
    expect(_ids(found.articles), [4]);
    expect(_ids(found.all), [1, 2, 3, 4]);
    expect(app.api.sent('GET', _list).last.query['q'], ['private words']);
    expect(app.jsonStore.values.toString(), isNot(contains('private words')));

    _filter(app).search('x' * 250);
    await _open(app);
    expect(app.api.sent('GET', _list).last.query['q']!.single, hasLength(200));
  });

  test('a new search cancels the one before, and only the newest answer is shown', () async {
    final late = Completer<FakeReply>();
    final app = _app(
      articles: (request) => switch (request.query['q']?.single) {
        'first' => late.future,
        'second' => _rows([_article(2)]),
        _ => _rows(_all),
      },
    );
    await _open(app);
    _filter(app).search('first');
    await pumpEventQueue();
    _filter(app).search('second');
    expect(_ids((await _open(app)).articles), [2]);

    // A read still running would be sent again after this answer; a cancelled one never is.
    late.complete(problemReply(503, 'INTERNAL_ERROR'));
    await pumpEventQueue();
    final shown = app.container.read(helpCenterProvider).value! as HelpOn<HelpCenter>;
    expect(_ids(shown.value.articles), [2]);
    expect(app.api.sent('GET', _list).where((request) => request.query['q']?.single == 'first'), hasLength(1));
  });

  test('a search that fails keeps what is on screen', () async {
    final app = _app(
      articles: (request) => request.query.containsKey('q') ? problemReply(500, 'INTERNAL_ERROR') : _rows(_all),
    );
    await _open(app);
    _filter(app).search('sim');
    app.watch(helpCenterProvider);
    await pumpEventQueue();
    final state = app.container.read(helpCenterProvider);
    expect(state.error, isA<ApiFailure>());
    expect(_ids((state.value! as HelpOn<HelpCenter>).value.articles), [1, 2, 3, 4]);
  });

  test('reading again with a search returns why the search failed, and its rows stay', () async {
    var down = false;
    final app = _app(
      articles: (request) {
        if (!request.query.containsKey('q')) return _rows(_all);
        return down ? problemReply(500, 'INTERNAL_ERROR') : _rows([_article(3)]);
      },
    );
    await _open(app);
    _filter(app).search('sim');
    await _open(app);

    down = true;
    expect(await app.container.read(helpCenterProvider.notifier).refresh(), isA<ApiFailure>());
    final shown = app.container.read(helpCenterProvider).value! as HelpOn<HelpCenter>;
    expect(_ids(shown.value.articles), [3]);
  });

  test('reading again with a search ends when the new rows are shown', () async {
    final again = Completer<FakeReply>();
    var searches = 0;
    final app = _app(
      articles: (request) {
        if (!request.query.containsKey('q')) return _rows(_all);
        return ++searches == 1 ? _rows([_article(3)]) : again.future;
      },
    );
    await _open(app);
    _filter(app).search('sim');
    await _open(app);

    var ended = false;
    final refreshing = app.container.read(helpCenterProvider.notifier).refresh().whenComplete(() => ended = true);
    await pumpEventQueue();
    expect(ended, isFalse);
    again.complete(_rows([_article(2)]));
    expect(await refreshing, isNull);
    final shown = app.container.read(helpCenterProvider).value! as HelpOn<HelpCenter>;
    expect(_ids(shown.value.articles), [2]);
  });

  for (final (name, held) in [('the list', false), ('the search', true)]) {
    test('a screen closed while $name is read again gets no failure', () async {
      final late = Completer<FakeReply>();
      var reads = 0;
      final app = _app(
        articles: (request) {
          if (request.query.containsKey('q') != held) return _rows(_all);
          return ++reads == 1 ? _rows(_all) : late.future;
        },
      );
      final screen = app.container.listen(helpCenterProvider, (_, _) {});
      _filter(app).search('sim');
      await app.container.read(helpCenterProvider.future);

      final refreshing = app.container.read(helpCenterProvider.notifier).refresh();
      await pumpEventQueue();
      screen.close();
      await pumpEventQueue();
      late.complete(_rows(_all));
      expect(await refreshing, isNull);
      expect(reads, 2);
    });
  }

  test('a screen closed while the settings are still read asks for nothing more', () async {
    final app = TestApp();
    final settings = Completer<FakeReply>();
    app.api.on('GET', _config, (_) => settings.future);
    final center = app.container.listen(helpCenterProvider, (_, _) {});
    final article = app.container.listen(helpArticleProvider('1-question'), (_, _) {});
    final refreshing = [
      app.container.read(helpCenterProvider.notifier).refresh(),
      app.container.read(helpArticleProvider('1-question').notifier).refresh(),
    ];
    await pumpEventQueue();
    center.close();
    article.close();
    await pumpEventQueue();
    settings.complete(FakeReply(200, contractRoute('GET', _config).example));
    expect(await Future.wait(refreshing), [null, null]);
    expect(app.api.requests.map((request) => request.path).toSet(), {_config});
  });

  test('a help centre that is switched off says so and calls none of its routes', () async {
    final app = _app(helpCenter: false);
    expect(await _center(app), isA<HelpOff<HelpCenter>>());
    _filter(app).search('sim');
    expect(await _center(app), isA<HelpOff<HelpCenter>>());
    expect(await app.container.read(helpCenterProvider.notifier).refresh(), isNull);
    expect(await _read(app, '1-question'), isA<HelpOff<HelpArticle?>>());
    expect(await app.container.read(helpArticleProvider('1-question').notifier).refresh(), isNull);
    await app.container.read(helpVoteProvider(1).notifier).vote('1-question', helpful: true);
    expect(app.api.requests.map((request) => request.path).toSet(), {_config});
  });

  test('a help centre switched off meanwhile closes what is open', () async {
    final app = _app();
    // The second read of the settings.
    _settings(app, helpCenter: false);
    await _open(app);
    await app.container.read(shopConfigProvider.notifier).refresh();
    await pumpEventQueue();
    expect(await _center(app), isA<HelpOff<HelpCenter>>());
  });

  test('settings that cannot be read count as a help centre that is on', () async {
    final app = TestApp();
    app.api.problem('GET', _config, 500, 'INTERNAL_ERROR');
    app.api.on('GET', _list, (_) => _rows(_all));
    expect(_ids((await _open(app)).articles), [1, 2, 3, 4]);
  });

  test('without a network the stored articles show, and reading again reports why it failed', () async {
    final app = _app();
    await _open(app);
    final next = TestApp(clock: () => DateTime.now().add(const Duration(hours: 1)));
    next.jsonStore.values.addAll(app.jsonStore.values);
    next.api.on('GET', _config, (_) => FakeReply.unreachable());
    next.api.on('GET', _list, (_) => FakeReply.unreachable());
    expect(_ids((await _open(next)).articles), [1, 2, 3, 4]);
    expect(await next.container.read(helpCenterProvider.notifier).refresh(), isA<NetworkFailure>());
    expect(_ids((await _open(next)).articles), [1, 2, 3, 4]);
  });

  test('a first read that failed can be tried again', () async {
    var online = false;
    final app = _app(articles: (_) => online ? _rows(_all) : FakeReply.unreachable());
    await expectLater(_center(app), throwsA(isA<NetworkFailure>()));

    online = true;
    expect(await app.container.read(helpCenterProvider.notifier).refresh(), isNull);
    expect(_ids((await _open(app)).articles), [1, 2, 3, 4]);
  });

  test('one article is read by its slug', () async {
    final app = _app();
    app.api.reply('GET', _one, _article(7));
    final article = (await _read(app, '7-question') as HelpOn<HelpArticle?>).value;
    expect(article?.question, 'How do I find my IMEI?');
    expect(article?.answer, 'Dial *#06# on the phone.');
    expect(app.api.sent('GET', _one).single.path, '/store/v1/help/7-question');
  });

  test('an unknown article does not exist, and nothing of it is kept', () async {
    final app = _app();
    app.api.problem('GET', _one, 404, 'NOT_FOUND');
    expect((await _read(app, '9-gone') as HelpOn<HelpArticle?>).value, isNull);
    expect(app.container.read(helpArticleProvider('9-gone')).error, isNull);
    expect(app.jsonStore.values.keys.where((key) => key.contains('9-gone')), isEmpty);
    expect(await app.container.read(helpArticleProvider('9-gone').notifier).refresh(), isNull);
  });

  test('an article unpublished while it is open stops existing, without a failure', () async {
    final app = _app();
    app.api.reply('GET', _one, _article(7));
    app.api.problem('GET', _one, 404, 'NOT_FOUND');
    await _read(app, '7-question');
    expect(await app.container.read(helpArticleProvider('7-question').notifier).refresh(), isNull);
    await pumpEventQueue();
    expect((await _read(app, '7-question') as HelpOn<HelpArticle?>).value, isNull);
    expect(app.jsonStore.values.keys.where((key) => key.contains('7-question')), isEmpty);
  });

  group('the vote', () {
    late TestApp app;
    setUp(() => app = _app());

    ActionState<void> state(int id) => app.container.read(helpVoteProvider(id));
    Future<void> vote(int id, {bool helpful = true}) =>
        app.container.read(helpVoteProvider(id).notifier).vote('$id-question', helpful: helpful);

    test('is sent once per article, also after the screen is opened again', () async {
      app.api.reply('POST', _vote, null);
      await Future.wait([vote(1, helpful: false), vote(1)]);
      expect(state(1), isA<ActionDone<void>>());
      app.container.read(helpVoteProvider(1).notifier).reset();
      await vote(1);
      expect(state(1), isA<ActionDone<void>>());
      expect(app.api.sent('POST', _vote).single.body, {'helpful': false});

      expect(state(2), isA<ActionIdle<void>>());
      await vote(2);
      expect(app.api.sent('POST', _vote).last.path, '/store/v1/help/2-question/vote');
      expect(app.api.sent('POST', _vote), hasLength(2));
    });

    test('that was refused can be sent again', () async {
      app.api.problem('POST', _vote, 429, 'RATE_LIMITED', headers: {'retry-after': '30'});
      app.api.reply('POST', _vote, null);
      await vote(1);
      expect((state(1).failure! as ApiFailure).retryAfter, const Duration(seconds: 30));
      await vote(1);
      expect(state(1), isA<ActionDone<void>>());
      expect(app.api.sent('POST', _vote), hasLength(2));
    });
  });
}
