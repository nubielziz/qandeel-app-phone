import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/content/application/content_controllers.dart';
import 'package:imei_hub/features/content/domain/site_page.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _list = '/store/v1/pages';
const _page = '/store/v1/pages/{slug}';

Map<String, Object?> _row(int number) => {
  ...(contractRoute('GET', _list).example! as List<dynamic>).first as Map<String, dynamic>,
  'slug': 'page-$number',
};

/// The next start of the app: the same disk, an hour later.
TestApp _later(TestApp before) =>
    TestApp(clock: () => DateTime.now().add(const Duration(hours: 1)))
      ..jsonStore.values.addAll(before.jsonStore.values);

void main() {
  late TestApp app;
  setUp(() => app = TestApp());

  Future<SitePage?> open(TestApp app, String slug) {
    app.watch(sitePageProvider(slug));
    return app.container.read(sitePageProvider(slug).future);
  }

  test('the list holds every published page, past the most one request can give', () async {
    app.api.on('GET', _list, (request) {
      final start = int.parse(request.query['_start']!.single);
      return FakeReply(
        200,
        [for (var number = start; number < 101 && number < start + 100; number++) _row(number)],
        {'x-total-count': '101'},
      );
    });
    app.watch(sitePagesProvider);
    final pages = await app.container.read(sitePagesProvider.future);
    expect(pages, hasLength(101));
    expect(pages.first.kind, SitePageKind.blog);
    expect([for (final request in app.api.sent('GET', _list)) request.query['_end']!.single], ['100', '200']);
  });

  test('a page keeps its Markdown as text, and a legal document says which version is in force', () async {
    app.api.reply('GET', _page, {
      ...contractRoute('GET', _page).example! as Map<String, dynamic>,
      'kind': 'legal',
      'slug': 'terms',
      'bodyMd': '# Terms\n\n<b>as written</b>',
      'legal': {
        'id': 3,
        'type': 'terms',
        'version': '2.0',
        'effectiveFrom': '2026-10-01T09:00:00.000Z',
        'requiresReacceptance': false,
      },
    });
    final page = await open(app, 'terms');
    expect(page?.body, '# Terms\n\n<b>as written</b>');
    expect(page?.legal, LegalVersion(version: '2.0', effectiveFrom: DateTime.utc(2026, 10, 1, 9)));
  });

  test('an unknown slug is a page that does not exist, not an error, and nothing of it is kept', () async {
    app.api.problem('GET', _page, 404, 'NOT_FOUND');
    expect(await open(app, 'nothing'), isNull);
    expect(app.container.read(sitePageProvider('nothing')).error, isNull);
    expect(app.jsonStore.values, isEmpty);
    expect(await app.container.read(sitePageProvider('nothing').notifier).refresh(), isNull);
  });

  test('any other refusal is an error', () async {
    app.api.problem('GET', _page, 500, 'INTERNAL_ERROR');
    app.watch(sitePageProvider('about'));
    await pumpEventQueue();
    expect(app.container.read(sitePageProvider('about')).error, isA<ApiFailure>());
    expect(await app.container.read(sitePageProvider('about').notifier).refresh(), isA<ApiFailure>());
  });

  test('a stored page shows without a network', () async {
    app.api.example('GET', _page);
    await open(app, 'about');
    final next = _later(app);
    next.api.on('GET', _page, (_) => FakeReply.unreachable());
    expect((await open(next, 'about'))?.title, 'About us');
    await pumpEventQueue();
    expect(next.api.sent('GET', _page), isNotEmpty);
    expect(next.container.read(sitePageProvider('about')).value?.title, 'About us');
  });

  test('a page that was taken down leaves the screen and the disk', () async {
    app.api.example('GET', _page);
    await open(app, 'about');
    final next = _later(app);
    next.api.problem('GET', _page, 404, 'NOT_FOUND');
    expect(await open(next, 'about'), isNotNull);
    await pumpEventQueue();
    expect(next.container.read(sitePageProvider('about')).value, isNull);
    expect(next.container.read(sitePageProvider('about')).error, isNull);
    expect(next.jsonStore.values, isEmpty);
  });

  test('a page published meanwhile appears when it is read again', () async {
    app.api.problem('GET', _page, 404, 'NOT_FOUND');
    app.api.example('GET', _page);
    expect(await open(app, 'about'), isNull);
    expect(await app.container.read(sitePageProvider('about').notifier).refresh(), isNull);
    expect(app.container.read(sitePageProvider('about')).value?.title, 'About us');
  });
}
