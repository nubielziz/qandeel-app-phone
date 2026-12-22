import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/chosen_categories.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';

CatalogCategory _category(int id, String name, int count) =>
    CatalogCategory(id: id, slug: '$id-group', name: name, type: ServiceType.imei, serviceCount: count);

ChosenCategory _choice(int id, {String? title, ShopLabel? label}) =>
    ChosenCategory(categoryId: id, title: title, label: label);

void main() {
  final listed = [_category(1, 'Carrier Unlock', 9), _category(2, 'Samsung FRP', 4), _category(3, 'Verizon', 7)];

  List<int> ids(List<CategoryEntry> rows) => [for (final row in rows) row.category.id];

  group('the card of the home page', () {
    test('has staff\'s choices in their order, with their names and labels', () {
      final hot = ShopLabel.of('HOT', '#e11d48');
      final rows = topCategories(listed, [_choice(3), _choice(1, title: 'Unlock a carrier', label: hot)]);
      expect(ids(rows), [3, 1]);
      expect(rows.map((row) => (row.name, row.label)), [('Verizon', null), ('Unlock a carrier', hot)]);
      expect(rows.last.category, listed.first);
    });

    test('skips a choice that is not listed and the second one of a category, and holds ten rows', () {
      expect(ids(topCategories(listed, [_choice(99), _choice(2), _choice(3), _choice(2)])), [2, 3]);
      expect(topCategories(listed, [_choice(2, title: 'First'), _choice(2, title: 'Second')]).single.name, 'First');
      final many = [for (var id = 1; id <= 14; id++) _category(id, 'Group $id', 5)];
      expect(ids(topCategories(many, [for (final category in many) _choice(category.id)])), [
        for (var id = 1; id <= 10; id++) id,
      ]);
    });

    test('has the nine categories with the most services when none of the choices is listed', () {
      final many = [for (var id = 1; id <= 12; id++) _category(id, 'Group $id', id)];
      for (final chosen in [
        <ChosenCategory>[],
        [_choice(99, title: 'Gone')],
      ]) {
        final rows = topCategories(many, chosen);
        expect(ids(rows), [for (var id = 12; id >= 4; id--) id]);
        expect(rows.every((row) => row.label == null && row.name == row.category.name), isTrue);
      }
      expect(ids(topCategories([_category(3, 'b', 4), _category(2, 'A', 4), _category(1, 'A', 4)], const [])), [
        1,
        2,
        3,
      ]);
      expect(topCategories(const [], [_choice(1)]), isEmpty);
    });
  });

  test('the menu of categories starts with staff\'s choices and keeps the order of the others', () {
    expect(ids(categoriesChosenFirst(listed, [_choice(3, title: 'Verizon first')])), [3, 1, 2]);
    expect(categoriesChosenFirst(listed, [_choice(3, title: 'Verizon first')]).first.name, 'Verizon first');
    expect(ids(categoriesChosenFirst(listed, const [])), [1, 2, 3]);
  });
}
