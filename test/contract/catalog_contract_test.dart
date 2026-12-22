import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/features/catalog/data/category_dto.dart';
import 'package:imei_hub/features/catalog/data/home_dto.dart';
import 'package:imei_hub/features/catalog/data/merchant_service_dto.dart';
import 'package:imei_hub/features/catalog/data/search_dto.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/data/suggest_dto.dart';

import '../support/contract.dart';

/// Keys of a public service the app has no use for.
const _unusedOfService = {
  // The API keeps it for old clients; `deliveryMinutes` and `etaText` say it better.
  'deliveryTime',
  // The number before its first hyphen is the id.
  'category.slug',
  // The amounts are already in the currency, for the country the request named.
  'price.fxRate',
  'price.taxCountry',
};

/// The same keys where a service is a part of a bigger answer.
Set<String> _unusedOfCards(String path) => {for (final key in _unusedOfService) '$path.$key'};

final _links = AppLinks('https://shop.example');

void main() {
  checkContract(
    'GET',
    '/store/v1/services/{slug}',
    (json) => object(ServiceDetailDto.fromJson)(json).toDomain(),
    // Search engines read these two, not people.
    ignored: {..._unusedOfService, 'seoTitle', 'seoDescription'},
  );
  checkContract(
    'GET',
    '/store/v1/services',
    (json) => [for (final row in listOf(ServiceDto.fromJson)(json)) row.toDomain()],
    ignored: _unusedOfService,
  );
  checkContract('GET', '/store/v1/categories', (json) => object(CategoriesDto.fromJson)(json).toDomain());
  checkContract(
    'GET',
    '/store/v1/search',
    (json) => object(SearchDto.fromJson)(json).toDomain(),
    ignored: {
      ..._unusedOfCards('hits'),
      // The lists show no number beside a filter but the categories', whose names the menu has already.
      for (final facet in const ['brand', 'network', 'country', 'type']) ...{
        'facets.$facet',
        'facets.$facet.value',
        'facets.$facet.count',
      },
      'facets.availability',
      'facets.availability.in_stock',
      'facets.availability.on_request',
      'facets.category.name',
      // The price filter has no slider to fit to a span.
      'priceRange',
      'priceRange.min',
      'priceRange.max',
    },
  );
  checkContract(
    'GET',
    '/store/v1/search/suggest',
    (json) => object(SuggestDto.fromJson)(json).toDomain(),
    // The app knows what it asked and reads an IMEI from its own text; a completion is shown as text whatever it names.
    ignored: {'q', 'intent', 'completions.kind'},
  );
  checkContract('GET', '/store/v1/home-banners', (json) => object(HomeBannersDto.fromJson)(json).toDomain(_links));
  checkContract(
    'GET',
    '/store/v1/home-sections',
    (json) => object(HomeSectionsDto.fromJson)(json).toDomain(_links),
    // Of the category only the slug leads to its list.
    ignored: {
      ..._unusedOfCards('sections.services'),
      ..._unusedOfCards('sections.voiceSearch.examples.results'),
      'sections.category.id',
      'sections.category.name',
    },
  );
  checkContract('GET', '/client/services', (json) {
    return [for (final row in listOf(MerchantServiceDto.fromJson)(json)) row.toDomain()];
  });
  checkContract('GET', '/client/services/{id}', (json) => object(MerchantServiceDetailDto.fromJson)(json).toDomain());

  // A row of the home page that cannot be read is left out, so the official examples are counted too.
  test('every row of the home examples is drawn', () {
    final banners = contractRoute('GET', '/store/v1/home-banners').example! as Json;
    expect(object(HomeBannersDto.fromJson)(banners).toDomain(_links), hasLength((banners['banners'] as List).length));
    final sections = contractRoute('GET', '/store/v1/home-sections').example! as Json;
    expect(
      object(HomeSectionsDto.fromJson)(sections).toDomain(_links),
      hasLength((sections['sections'] as List).length),
    );
  });
}
