import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/features/catalog/data/home_dto.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/domain/overview.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';

import 'catalog_fixtures.dart';

const _media = '/store/v1/media/7db48410b0249faa175969aa2caa6d316adf34466f57a071ce6ad60e7bb1e022.jpg';
final _links = AppLinks('https://shop.example');

Json _services(int id, [Json patch = const {}]) => {
  'id': id,
  'title': 'Section $id',
  'kind': 'services',
  'source': 'manual',
  'category': null,
  'subtitle': null,
  'label': null,
  'rowCount': null,
  'cardSize': null,
  'style': 'plain',
  'services': [cardJson(id * 10 + 1), cardJson(id * 10 + 2)],
  'images': <Object>[],
  'voiceSearch': null,
  ...patch,
};

Json _picture(int id, [Json patch = const {}]) => {
  'id': id,
  'title': 'Offer $id',
  'linkUrl': null,
  'imageUrl': _media,
  'width': 1200,
  'height': 400,
  ...patch,
};

Json _images(int id, [Json patch = const {}]) => _services(id, {
  'kind': 'images',
  'source': null,
  'services': <Object>[],
  'images': [_picture(id * 10 + 1)],
  ...patch,
});

Json _example([Json patch = const {}]) => {
  'transcript': 'My Pixel asks for the old account',
  'phrases': [
    {'spoken': 'My Pixel', 'term': 'Pixel', 'label': 'Phone'},
  ],
  'understood': 'Pixel account lock',
  'results': [cardJson(1), cardJson(2)],
  ...patch,
};

Json _voiceValue({String url = 'https://t.me/ExampleBot', List<Object>? examples}) => {
  'eyebrow': 'On Telegram',
  'body': 'Send a voice note.',
  'cta': 'Open',
  'steps': [
    for (var i = 1; i <= 5; i++) {'title': 'Step $i', 'body': 'Body $i'},
  ],
  'bot': {'name': 'Example Bot', 'handle': '@ExampleBot', 'url': url},
  'greeting': 'Hello',
  'examples': examples ?? [_example()],
};

Json _voice(int id, [Json patch = const {}]) => _services(id, {
  'kind': 'voice_search_bot',
  'source': null,
  'services': <Object>[],
  'voiceSearch': _voiceValue(),
  ...patch,
});

List<HomeSection> _read(List<Object?> sections) => HomeSectionsDto.fromJson({'sections': sections}).toDomain(_links);

List<int> _ids(List<Object?> sections) => [for (final section in _read(sections)) section.id];

ServicesSection _servicesOf(Json patch) => _read([_services(1, patch)]).single as ServicesSection;

void main() {
  test('keeps the order of the API and at most 12 drawn sections', () {
    expect(_ids([_services(1), _images(2), _services(3)]), [1, 2, 3]);
    final broken = [
      for (var i = 100; i < 105; i++) _services(i, {'services': <Object>[]}),
    ];
    final good = [for (var i = 1; i <= 15; i++) _services(i)];
    expect(_ids([...broken, ...good]), [for (var i = 1; i <= 12; i++) i]);
    expect(_read([]), isEmpty);
  });

  test('a row that cannot be drawn is left out and the others stay', () {
    expect(
      _ids([
        null,
        'row',
        <Object>[],
        <String, dynamic>{},
        _services(1, {'kind': 'video'}),
        _services(2, {'services': <Object>[]}),
        _services(3, {'services': 'x'}),
        _services(4, {'title': '   '}),
        _services(5, {'title': 5}),
        _services(6, {'id': '6'}),
        _images(7, {'images': null}),
        _images(8, {
          'images': [
            _picture(1, {'width': 0}),
          ],
        }),
        _voice(9, {'voiceSearch': null}),
        _services(10),
      ]),
      [10],
    );
  });

  test('a card that cannot be drawn costs only itself', () {
    final section = _servicesOf({
      'services': [
        null,
        'card',
        {...cardJson(1), 'id': '1'},
        {...cardJson(2), 'slug': ''},
        {...cardJson(3), 'title': '  '},
        {...cardJson(4), 'price': null},
        {
          ...cardJson(5),
          'price': {'currency': 'USD', 'gross': 9},
        },
        {...cardJson(6), 'listedAt': 'yesterday'},
        cardJson(8),
      ],
    });
    expect(section.services.map((card) => card.id), [8]);
  });

  test('every decoration is read on its own', () {
    final plain = _servicesOf({});
    expect(
      (plain.subtitle, plain.label, plain.highlighted, plain.rows, plain.cardSize),
      (null, null, false, 1, HomeCardSize.full),
    );

    final all = _servicesOf({
      'subtitle': '  Until Sunday ',
      'label': {'text': ' NEW ', 'color': '#16A34A'},
      'style': 'highlight',
      'rowCount': 3,
      'cardSize': 'compact',
    });
    expect(all.subtitle, 'Until Sunday');
    expect(all.label, ShopLabel.of('NEW', '#16a34a'));
    expect((all.highlighted, all.rows, all.cardSize), (true, 3, HomeCardSize.compact));

    final damaged = _servicesOf({
      'subtitle': 7,
      'label': <Object>[],
      'style': 9,
      'rowCount': 'many',
      'cardSize': <String, Object>{},
    });
    expect(
      (damaged.subtitle, damaged.label, damaged.highlighted, damaged.rows, damaged.cardSize),
      (null, null, false, 1, HomeCardSize.full),
    );
    for (final label in <Object>[
      'HOT',
      {'text': '', 'color': '#e11d48'},
      {'text': 'HOT', 'color': 'red'},
      {'text': 'A' * 17, 'color': '#e11d48'},
    ]) {
      expect(_servicesOf({'label': label}).label, isNull, reason: '$label');
    }
    for (final rows in [0, -1, 1.5]) {
      expect(_servicesOf({'rowCount': rows}).rows, 1, reason: '$rows');
    }
  });

  test('view all leads to the section\'s category, else to the list in its order', () {
    ServicesDestination? viewAll(Object? source, {Object? category}) =>
        _servicesOf({'source': source, 'category': category}).viewAll;
    const group = {'id': 4, 'slug': '4-carrier-unlock', 'name': 'Carrier Unlock'};

    expect(viewAll('popular'), const ServicesDestination(sort: 'popular'));
    expect(viewAll('newest'), const ServicesDestination(sort: 'newest'));
    // With its sort named, so that the list drops the filters it was left with.
    expect(viewAll('featured'), const ServicesDestination(sort: 'group'));
    expect(viewAll('manual', category: group), const ServicesDestination(categories: ['4-carrier-unlock']));
    for (final source in ['manual', 'random', null]) {
      expect(viewAll(source), isNull, reason: '$source');
    }
    expect(viewAll('manual', category: {...group, 'slug': ''}), isNull);
  });

  group('pictures', () {
    List<HomePicture> pictures(List<Object?> rows) =>
        (_read([
                  _images(1, {'images': rows}),
                ]).single
                as ImagesSection)
            .images;

    test('need a title, a picture of the API and a size', () {
      final read = pictures([
        _picture(1, {'imageUrl': 'https://evil.example/a.jpg'}),
        _picture(2, {'imageUrl': '/images/home.jpg'}),
        _picture(3, {'imageUrl': null}),
        _picture(4, {'title': ' '}),
        _picture(5, {'height': 0}),
        _picture(6, {'width': '1200'}),
        null,
        _picture(7),
      ]);
      expect(read.map((picture) => picture.id), [7]);
      expect(read.single.picturePath, _media);
    });

    test('lead where a staff link leads, and stay without a usable one', () {
      final read = pictures([
        _picture(1, {'linkUrl': '/en/services?sort=newest'}),
        _picture(2, {'linkUrl': 'https://example.com/offer?a=1'}),
        _picture(3, {'linkUrl': 'javascript:alert(1)'}),
        _picture(4, {'linkUrl': 'http://example.com'}),
        _picture(5),
        _picture(6, {'linkUrl': 5}),
      ]);
      expect(read.map((picture) => picture.destination), [
        const ServicesDestination(sort: 'newest'),
        AppDestination.webPage(Uri.parse('https://example.com/offer?a=1')),
        null,
        null,
        null,
        null,
      ]);
    });
  });

  test('the banners are read like pictures, at most 12', () {
    final banners = HomeBannersDto.fromJson({
      'banners': [
        _picture(100, {'title': ''}),
        'x',
        for (var i = 1; i <= 14; i++) _picture(i),
      ],
    }).toDomain(_links);
    expect(banners.map((banner) => banner.id), [for (var i = 1; i <= 12; i++) i]);
  });

  group('the voice search section', () {
    VoiceSearch voice(Json value) =>
        (_read([
                  _voice(1, {'voiceSearch': value}),
                ]).single
                as VoiceSearchSection)
            .voice;

    test('keeps what the API sends', () {
      final read = voice(_voiceValue());
      expect(
        (read.eyebrow, read.body, read.cta, read.greeting),
        ('On Telegram', 'Send a voice note.', 'Open', 'Hello'),
      );
      expect(read.steps, hasLength(5));
      expect(read.bot, (name: 'Example Bot', handle: '@ExampleBot', address: Uri.parse('https://t.me/ExampleBot')));
      expect(read.examples.single.results.map((card) => card.id), [1, 2]);
    });

    test('opens only a Telegram link', () {
      for (final url in [
        '',
        'http://t.me/ExampleBot',
        'https://t.me.evil.example/ExampleBot',
        'https://example.com/ExampleBot',
        'https://user@t.me/ExampleBot',
        'https://t.me:8443/ExampleBot',
        r'https://t.me\@evil.example',
        'https://t.me/Example Bot',
        'tg://resolve?domain=ExampleBot',
      ]) {
        expect(
          _read([
            _voice(1, {'voiceSearch': _voiceValue(url: url)}),
          ]),
          isEmpty,
          reason: url,
        );
      }
      expect(voice(_voiceValue(url: 'https://t.me/ExampleBot?start=voice')).bot.address.query, 'start=voice');
    });

    test('leaves out an example with nothing to show and keeps at most 3 of everything', () {
      final read = voice(
        _voiceValue(
          examples: [
            _example({'transcript': ''}),
            _example({'understood': ' '}),
            _example({'phrases': <Object>[]}),
            _example({
              'phrases': [
                {'spoken': 'x', 'term': ' ', 'label': ''},
              ],
            }),
            _example({
              'results': ['no card'],
            }),
            'no example',
            for (var i = 1; i <= 4; i++)
              _example({
                'transcript': '  example\n  $i ',
                'phrases': [
                  for (var n = 1; n <= 4; n++) {'spoken': 'spoken $n', 'term': 'term $n', 'label': ''},
                ],
                'results': [for (var n = 1; n <= 4; n++) cardJson(n)],
              }),
          ],
        ),
      );
      expect(read.examples.map((example) => example.transcript), ['example 1', 'example 2', 'example 3']);
      expect(read.examples.first.phrases, hasLength(3));
      expect(read.examples.first.results, hasLength(3));
    });

    test('comes first, and only once', () {
      expect(_ids([_services(1), _images(2), _voice(3), _services(4), _voice(5)]), [3, 1, 2, 4]);
    });
  });

  test('the overview counts brands and networks and finds the lowest price', () {
    final services = [
      for (final json in [
        cardJson(1, brand: 'Samsung', network: 'EE', gross: '20'),
        cardJson(2, brand: 'Apple', gross: '5.5000'),
        cardJson(3, brand: 'Samsung', gross: '9'),
        cardJson(4, brand: 'LG'),
        cardJson(5, brand: ''),
      ])
        ServiceDto.fromJson(json).toDomain(),
    ];
    final overview = catalogOverview(services, total: 1200);
    expect(overview.serviceCount, 1200);
    expect(overview.brands, [(name: 'Samsung', count: 2), (name: 'Apple', count: 1), (name: 'LG', count: 1)]);
    expect(overview.networks, [(name: 'EE', count: 1)]);
    expect(overview.lowestPrice?.amount, '5.5000');
    expect(catalogOverview(const [], total: 0).lowestPrice, isNull);
  });
}
