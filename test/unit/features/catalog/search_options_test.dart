import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/search_options.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/domain/suggestions.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

SuggestedService _service(int id) => SuggestedService(
  id: id,
  slug: 'service-$id',
  title: 'Service $id',
  titleParts: titleParts('Service $id', 'Service $id'),
  brand: 'Samsung',
  network: '',
  type: ServiceType.imei,
  category: const ServiceCategory(id: 1, name: 'Unlock'),
  picturePath: null,
  availability: ServiceAvailability.inStock,
  net: Money.parse('10', 'USD'),
  gross: Money.parse('10', 'USD'),
);

SuggestFilter _filter(SuggestFilterKind kind, String value, String label) =>
    SuggestFilter(kind: kind, value: value, label: label, count: 1);

SuggestAnswer _answer({
  String? ghost = 'ung',
  List<String> completions = const ['samsung', 'samsung frp'],
  List<SuggestedService>? services,
  List<SuggestFilter>? filters,
  String? didYouMean,
  List<String> popular = const [],
}) => SuggestAnswer(
  engine: SearchEngine.typesense,
  ghost: ghost,
  completions: completions,
  services: services ?? [_service(1), _service(2)],
  filters: filters ?? [_filter(SuggestFilterKind.brand, 'Samsung', 'Brand: Samsung')],
  didYouMean: didYouMean,
  popular: popular,
);

void main() {
  group('the highlighted title', () {
    String marked(List<TitlePart> parts) =>
        [for (final part in parts) part.marked ? '[${part.text}]' : part.text].join();

    test('reads only marks and HTML escapes', () {
      expect(
        marked(titleParts('Samsung FRP & KG', '<mark>Samsung</mark> FRP &amp; <mark>KG</mark>')),
        '[Samsung] FRP & [KG]',
      );
      expect(
        marked(titleParts('R&D "Plus" \'z\' B', 'R&amp;D &quot;Plus&quot; &#39;z&#39; &#x42;')),
        'R&D "Plus" \'z\' B',
      );
      expect(
        marked(
          titleParts(
            '<script>alert(1)</script> <b>bold</b> x',
            '&lt;script&gt;alert(1)&lt;/script&gt; <b>bold</b> <mark>x</mark>',
          ),
        ),
        '<script>alert(1)</script> <b>bold</b> [x]',
      );
      expect(marked(titleParts('a b c', 'a <mark>b c')), 'a [b c]');
      expect(marked(titleParts('a b', 'a</mark> b')), 'a b');
      const unchanged = '&nbsp; &#0; &#xD800; &bogus;';
      expect(marked(titleParts(unchanged, unchanged)), unchanged);
    });

    test('a highlight that does not spell the title gives the plain title', () {
      expect(marked(titleParts('R&D Check', '<mark>R&amp;D</mark> Check')), '[R&D] Check');
      expect(marked(titleParts('R&D Check', '<mark>Other</mark>')), 'R&D Check');
      expect(marked(titleParts('R&D Check', '')), 'R&D Check');
      expect(titleParts('', ''), isEmpty);
    });
  });

  test('the ghost shortens while the person types along with it', () {
    String ghost(String answerFor, String? ghost, String value) =>
        ghostFor(answerFor: answerFor, ghost: ghost, value: value);

    expect(ghost('icl', 'oud', 'icl'), 'oud');
    expect(ghost('SAMS', 'ung', 'SAMS'), 'ung');
    expect(ghost('samsung ', 'frp', 'samsung '), 'frp');
    expect(ghost('icl', 'oud', 'iclo'), 'ud');
    expect(ghost('icl', 'oud', 'iclOU'), 'd');
    expect(ghost('icl', 'oud', 'icloud'), '');
    expect(ghost('samsung', ' frp', 'samsung '), 'frp');
    for (final other in ['icla', 'ic', '']) {
      expect(ghost('icl', 'oud', other), '', reason: other);
    }
    expect(ghost('icl', null, 'icl'), '');
  });

  test('a text is known again whatever its case and inner spaces, not without its trailing space', () {
    expect(suggestKey('  Samsung   FRP'), 'samsung frp');
    expect(suggestKey('samsung '), 'samsung ');
    expect(suggestKey('samsung   '), 'samsung ');
    expect(suggestKey('   '), '');
  });

  group('the options', () {
    test('a typed text gets completions, the ghost\'s phrase first and once, services and filters', () {
      final options = searchOptions(value: 'sams', answer: _answer(), answerFor: 'sams', recent: ['frp']);
      expect(options.ghost, 'ung');
      expect(options.completions, ['samsung', 'samsung frp']);
      expect(options.services, hasLength(2));
      expect(options.filters, hasLength(1));
      expect(options.recent, isEmpty);
    });

    test('an empty box gets the recent searches, then the popular ones that are not among them', () {
      final options = searchOptions(
        value: '  ',
        answer: _answer(ghost: null, popular: ['icloud', 'frp', 'imei check']),
        answerFor: '',
        recent: ['FRP', 'unlock'],
      );
      expect(options.recent, ['FRP', 'unlock']);
      expect(options.popular, ['icloud', 'imei check']);
      expect(options.services, isEmpty);
    });

    test('an empty box ignores the answer of another text', () {
      final options = searchOptions(
        value: '',
        answer: _answer(popular: ['icloud']),
        answerFor: 'sams',
      );
      expect(options, const SearchOptions());
    });

    test('an IMEI offers nothing', () {
      expect(
        searchOptions(value: '4901 5420 3237 518', answer: _answer(), answerFor: 'sams', recent: ['frp']),
        const SearchOptions(),
      );
    });

    test('the correction is offered only when it says something new', () {
      final fresh = searchOptions(
        value: 'samsng frp ',
        answer: _answer(ghost: null, completions: [], didYouMean: 'samsung frp'),
        answerFor: 'samsng frp ',
      );
      expect(fresh.completions, isEmpty);
      expect(fresh.didYouMean, 'samsung frp');

      final covered = searchOptions(
        value: 'samsng fr',
        answer: _answer(ghost: null, completions: ['samsung frp'], didYouMean: 'samsung fr'),
        answerFor: 'samsng fr',
      );
      expect(covered.completions, ['samsung frp']);
      expect(covered.didYouMean, isNull);
    });

    test('the typed text itself is never offered', () {
      final options = searchOptions(
        value: 'Samsung',
        answer: _answer(ghost: null, completions: ['samsung']),
      );
      expect(options.completions, isEmpty);
    });

    test('a phone gets 3 phrases, 4 services and 2 filters at most', () {
      final options = searchOptions(
        value: 'sams',
        answer: _answer(
          ghost: null,
          completions: [for (var i = 0; i < 6; i++) 'samsung $i'],
          services: [for (var i = 1; i <= 6; i++) _service(i)],
          filters: [for (var i = 0; i < 4; i++) _filter(SuggestFilterKind.brand, 'b$i', 'B$i')],
          didYouMean: 'sanyo',
        ),
        answerFor: 'sams',
      );
      expect(options.completions, ['samsung 0', 'samsung 1', 'samsung 2']);
      expect(options.didYouMean, isNull);
      expect(options.services, hasLength(4));
      expect(options.filters, hasLength(2));
    });
  });

  group('a filter chip', () {
    test('keeps the typed words it does not stand for', () {
      final brand = _filter(SuggestFilterKind.brand, 'samsung', 'Samsung');
      expect(queryForFilter('samsung frp', brand), CatalogQuery(search: 'frp', brands: ['Samsung']));
      expect(queryForFilter('sams', brand), CatalogQuery(brands: ['Samsung']));
      expect(
        queryForFilter('vod', _filter(SuggestFilterKind.network, 'vodafone', 'Network: Vodafone')),
        CatalogQuery(networks: ['vodafone']),
      );
      expect(
        queryForFilter('united unlock', _filter(SuggestFilterKind.country, 'GB', 'Country: United Kingdom')),
        CatalogQuery(search: 'unlock', countries: ['GB']),
      );
      expect(
        queryForFilter('carrier unlock iphone', _filter(SuggestFilterKind.category, '4', 'Category: Carrier unlock')),
        CatalogQuery(search: 'iphone', categories: [(id: 4, name: 'Carrier unlock')]),
      );
    });

    test('sends the value when the label does not spell it', () {
      expect(
        queryForFilter('x', _filter(SuggestFilterKind.brand, 'lg', 'LG Electronics')),
        CatalogQuery(search: 'x', brands: ['lg']),
      );
    });
  });

  test('a completion is the typed part and the rest, or all of it for a typo match', () {
    expect(completionParts('samsung frp', 'Sams'), (typed: 'sams', rest: 'ung frp'));
    expect(completionParts('samsung frp', 'samsung '), (typed: 'samsung', rest: ' frp'));
    expect(completionParts('samsung frp', 'samsng'), (typed: '', rest: 'samsung frp'));
  });
}
