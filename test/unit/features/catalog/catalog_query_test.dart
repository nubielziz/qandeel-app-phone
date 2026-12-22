import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/category_groups.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

import 'catalog_fixtures.dart';

CatalogCategory _category(int id, {ServiceType type = ServiceType.imei, int count = 1, String? name}) =>
    CatalogCategory(id: id, slug: '$id-group', name: name ?? 'Group $id', type: type, serviceCount: count);

final _listed = [_category(1, name: 'Apple'), _category(2, name: 'Samsung'), _category(4, name: 'Carrier unlock')];

void main() {
  group('CatalogQuery', () {
    test('every spelling of one filter is the same query', () {
      final a = CatalogQuery(
        search: ' unlock ',
        types: [ServiceType.server, ServiceType.imei],
        brands: ['Samsung', 'Apple', 'Samsung'],
        countries: ['US', 'GB'],
        categories: [(id: 4, name: 'Carrier unlock'), (id: 1, name: 'Apple')],
      );
      final b = CatalogQuery(
        search: 'unlock',
        types: [ServiceType.imei, ServiceType.server],
        brands: ['Apple', 'Samsung'],
        countries: ['GB', 'US'],
        categories: [(id: 1, name: 'Apple'), (id: 4, name: 'Carrier unlock'), (id: 4, name: 'again')],
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.categories.map((category) => category.id), [1, 4]);
    });

    test('drops control characters, empty values and unknown types', () {
      final query = CatalogQuery(
        search: '\u0000 ',
        types: [ServiceType.unknown, ServiceType.file],
        brands: ['\u0000', 'Ap\u0000ple', '  '],
        networks: ['\u0000x'],
      );
      expect(query.search, isEmpty);
      expect(query.types, [ServiceType.file]);
      expect(query.brands, ['Apple']);
      expect(query.networks, ['x']);
      expect(CatalogQuery(search: 'a\u0000b\tc\nd\u007f').search, 'abcd');
    });

    test('a text with nothing to search for is no search, and a long one is cut', () {
      for (final text in ['&', '()', '😀', '&amp;']) {
        expect(CatalogQuery(search: text).isSearch, isFalse, reason: text);
      }
      expect(CatalogQuery(search: 'x' * 150).search, hasLength(100));
      // Never half of an emoji.
      expect(CatalogQuery(search: '${'x' * 99}😀').search, 'x' * 99);
    });

    test('reads the digits of an Arabic keyboard, as an IMEI is typed there', () {
      expect(CatalogQuery(search: '٣٥٦٩٣٨٠٣٥٦٤٣٨٠٩').search, '356938035643809');
      expect(CatalogQuery(search: 'iPhone ۱۶').search, 'iPhone 16');
    });

    test('offers six sorts for each kind of list, the other kind\'s sort becomes the default', () {
      expect(ServiceSort.offered(search: false), [
        ServiceSort.group,
        ServiceSort.popular,
        ServiceSort.newest,
        ServiceSort.priceAsc,
        ServiceSort.priceDesc,
        ServiceSort.title,
      ]);
      expect(ServiceSort.offered(search: true).first, ServiceSort.relevance);
      expect(CatalogQuery().sort, ServiceSort.group);
      expect(CatalogQuery(search: 'frp').sort, ServiceSort.relevance);
      expect(CatalogQuery(sort: ServiceSort.relevance).sort, ServiceSort.group);
      expect(CatalogQuery(search: 'frp', sort: ServiceSort.group).sort, ServiceSort.relevance);
      expect(CatalogQuery(search: 'frp', sort: ServiceSort.title).sort, ServiceSort.title);
    });

    test('keeps a price range in order, within 12 digits, and a lowest price of 0 bounds nothing', () {
      (int?, int?) range(int? min, int? max) {
        final query = CatalogQuery(minPrice: min, maxPrice: max);
        return (query.minPrice, query.maxPrice);
      }

      expect(range(5, 20), (5, 20));
      expect(range(10, null), (10, null));
      expect(range(10, 10), (10, 10));
      expect(range(30, 10), (10, 30));
      expect(range(0, 20), (null, 20));
      expect(range(20, 0), (null, 20));
      expect(range(0, null), (null, null));
      expect(range(-1, 999999999999), (null, 999999999999));
      expect(range(1000000000000, null), (null, null));
    });

    test('is built from a link to the list', () {
      final query = CatalogQuery.fromDestination(
        const ServicesDestination(
          types: ['rent', 'imei', 'bogus'],
          brands: ['Apple'],
          categories: ['4-old-name', '2', '99-old-phones', '4-carrier-unlock', 'zz'],
          minPrice: 30,
          maxPrice: 10,
          inStockOnly: true,
          sort: 'price_desc',
        ),
        _listed,
      );
      expect(query.types, [ServiceType.imei, ServiceType.rent]);
      expect(query.categories, [
        (id: 2, name: 'Samsung'),
        (id: 4, name: 'Carrier unlock'),
        // Not listed: shown so that it can be removed, never asked for.
        (id: null, name: 'old phones'),
        (id: null, name: 'zz'),
      ]);
      expect((query.minPrice, query.maxPrice, query.inStockOnly, query.sort), (10, 30, true, ServiceSort.priceDesc));
    });

    test('a link with an unknown sort, or the old default one, gives the default order', () {
      for (final word in ['featured', 'Popular', 'price', null]) {
        expect(CatalogQuery.fromDestination(ServicesDestination(sort: word), _listed).sort, ServiceSort.group);
      }
    });
  });

  group('the Categories menu', () {
    final groups = [
      _category(1, count: 5),
      _category(2, type: ServiceType.server, count: 3),
      _category(3, count: 0),
      _category(4, type: ServiceType.remote, count: 2),
      _category(5, type: ServiceType.server, count: 0),
    ];

    List<int> ids(List<ServiceType> types, [Set<int> chosen = const {}]) => [
      for (final row in menuCategories(groups, types: types, chosen: chosen, searching: false)) row.category.id,
    ];

    test('lists the categories that hold something of the chosen types, and every chosen one', () {
      expect(ids([]), [1, 2, 4]);
      expect(ids([ServiceType.imei]), [1]);
      expect(ids([ServiceType.file]), isEmpty);
      expect(ids([ServiceType.imei, ServiceType.remote]), [1, 4]);
      expect(ids([ServiceType.imei], {2}), [1, 2]);
      expect(ids([ServiceType.imei], {5}), [1, 5]);
      expect(ids([], {3}), [1, 2, 3, 4]);
    });

    test('during a search the numbers are the matches', () {
      final rows = menuCategories(groups, types: [], chosen: {1}, searching: true, matches: {2: 4});
      expect([for (final row in rows) (row.category.id, row.count)], [(1, 0), (2, 4)]);
    });

    test('during a search without numbers it shows none', () {
      final rows = menuCategories(groups, types: [], chosen: {}, searching: true);
      expect([for (final row in rows) (row.category.id, row.count)], [(1, null), (2, null), (4, null)]);
    });
  });

  test('a list in the group order is cut into runs of one category, never merged', () {
    Service service(int id, int category) => ServiceDto.fromJson(cardJson(id, category: category)).toDomain();
    final groups = groupByCategory([service(1, 4), service(2, 4), service(3, 7), service(4, 4)]);
    expect(
      [
        for (final group in groups) (group.category.id, [for (final service in group.services) service.id]),
      ].toString(),
      '[(4, [1, 2]), (7, [3]), (4, [4])]',
    );
    expect(groupByCategory(const []), isEmpty);
  });

  test('the price list takes a text of 200 characters, a numeric category and a known type', () {
    final query = MerchantPriceQuery(search: ' ${'x' * 250} ', type: ServiceType.unknown, categoryId: 0);
    expect(query.search, hasLength(200));
    // The last character takes two code units, and half of it is no text.
    expect(MerchantPriceQuery(search: '${'x' * 199}🔥').search, 'x' * 199);
    expect((query.type, query.categoryId, query.sort), (null, null, PriceListSort.category));
    expect(MerchantPriceQuery(categoryId: 10000000000000000).categoryId, isNull);
    expect(MerchantPriceQuery(search: 'frp'), MerchantPriceQuery(search: ' frp '));
  });
}
