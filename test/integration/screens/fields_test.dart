import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/navigation/app_routes.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/checkout/presentation/purchase_parts.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';

import '../support/local_backend.dart';
import '../support/real_phone.dart';

const _imei = '490154203237518';

/// The same number as a person with an Arabic keyboard types it.
const _imeiInArabic = '٤٩٠١٥٤٢٠٣٢٣٧٥١٨';

final Finder _boxes = find.byType(OrderFieldBox);

List<ServiceDetail>? _read;

/// Every service on offer with what an order of it asks for, read once for all tests.
Future<List<ServiceDetail>> _offers(RealPhone phone) async {
  if (_read case final offers?) return offers;
  final catalog = phone.container.read(catalogRepositoryProvider);
  final listed = await catalog.services(CatalogQuery(), currency: 'USD', start: 0, limit: 100);
  final offers = <ServiceDetail>[];
  for (final service in listed.items) {
    try {
      offers.add(await catalog.service(service.slug, currency: 'USD'));
    } on ApiFailure {
      // Taken off sale since the list was read.
    }
  }
  return _read = offers;
}

/// A few services that show every kind of field and of quantity on offer, the one that requires the most first.
List<ServiceDetail> _ofEveryKind(List<ServiceDetail> offers) {
  int demands(ServiceDetail offer) => offer.fields.where((field) => field.required).length;
  final seen = <Object>{};
  final chosen = <ServiceDetail>[];
  for (final offer in [...offers]..sort((a, b) => demands(b).compareTo(demands(a)))) {
    final kinds = {
      offer.quantity.mode.runtimeType,
      for (final field in offer.fields) ...{field.type, field.required},
    };
    if (seen.containsAll(kinds)) continue;
    seen.addAll(kinds);
    chosen.add(offer);
  }
  return chosen;
}

/// The longest form that asks for an IMEI and a quantity, with nothing in it that needs a value of a special form.
ServiceDetail _withQuantity(List<ServiceDetail> offers) {
  const plain = {OrderFieldType.imei, OrderFieldType.select};
  final fitting = offers.where(
    (offer) =>
        offer.quantity.mode is RangeQuantity &&
        offer.fields.any((field) => field.type == OrderFieldType.imei) &&
        offer.fields.every((field) => plain.contains(field.type)),
  );
  return fitting.reduce((longest, offer) => offer.fields.length > longest.fields.length ? offer : longest);
}

Future<void> _signIn(RealPhone phone, TestAccount account) async {
  await phone.signIn(account);
  await phone.sees('Search or enter an IMEI');
}

/// Goes over the page of a service, which names everything the form asks for, to its order form.
Future<void> _openForm(RealPhone phone, ServiceDetail offer) async {
  await phone.follow(AppDestination.service(offer.service.slug));
  await phone.sees('Order now');
  expect(phone.words, containsAll([for (final field in offer.fields) field.label]), reason: offer.service.title);
  await phone.tap('Order now');
  await phone.sees('Continue to payment');
  await phone.look(600);
}

Future<void> _fill(RealPhone phone, List<OrderField> fields) async {
  for (final field in fields) {
    final box = find.byWidgetPredicate((widget) => widget is OrderFieldBox && widget.field.key == field.key);
    if (field.type == OrderFieldType.select) {
      await phone.tap(find.descendant(of: box, matching: find.byType(ChoiceField)));
      await phone.tap(find.widgetWithText(RadioRow, field.options.last));
      await phone.look();
    } else {
      await phone.type(find.descendant(of: box, matching: find.byType(EditableText)), '49-015420 323751 8');
    }
  }
}

/// A customer without a country is asked for it.
Future<void> _chooseCountry(RealPhone phone) async {
  final box = find.byWidgetPredicate((widget) => widget is ChoiceField && widget.label == 'Country');
  if (box.evaluate().isEmpty) return;
  await phone.tap(box);
  await phone.tap(find.byType(RadioRow));
  await phone.look();
}

Map<String, String> _typed(RealPhone phone) => {
  for (final box in phone.tester.widgetList<OrderFieldBox>(_boxes)) box.field.key: box.value,
};

String _quantity(RealPhone phone) => phone.tester.widget<QuantityBox>(find.byType(QuantityBox)).value;

void main() {
  usePhones();

  group('order fields', skip: LocalBackend.skip, () {
    late final TestAccount merchant;
    late final TestAccount customer;

    setUpAll(() async {
      merchant = await LocalBackend.instance.newAccount(isMerchant: true);
      customer = await LocalBackend.instance.newAccount();
      await LocalBackend.instance.credit(merchant, '900');
    });

    for (final isMerchant in [true, false]) {
      final who = isMerchant ? 'merchant' : 'customer';

      phoneTest('the form of a $who asks once for every field, as the shop does, and leads to an empty one', (
        phone,
      ) async {
        await _signIn(phone, isMerchant ? merchant : customer);
        final outOfSight = <String>[];
        for (final offer in _ofEveryKind(await _offers(phone))) {
          final ServiceDetail(:fields, :quantity, service: Service(:title)) = offer;
          await _openForm(phone, offer);
          final boxes = phone.tester.widgetList<OrderFieldBox>(_boxes);
          expect([for (final box in boxes) box.field.key], [for (final field in fields) field.key], reason: title);
          expect(
            phone.words,
            containsAllInOrder([for (final field in fields) FieldLabel.words(field.label, optional: !field.required)]),
            reason: title,
          );
          expect(
            find.byType(QuantityBox).evaluate().isNotEmpty,
            quantity.mode is RangeQuantity || quantity.mode is PackQuantity,
            reason: title,
          );
          final first = fields.indexWhere((field) => field.required);
          if (first >= 0) {
            final page = find.ancestor(of: _boxes.first, matching: find.byType(Scrollable)).first;
            final position = phone.tester.state<ScrollableState>(page).position;
            position.jumpTo(position.maxScrollExtent);
            await phone.tap('Continue to payment');
            await phone.look(600);
            expect(
              find.descendant(of: _boxes, matching: find.text('This field is required.')),
              findsNWidgets(fields.where((field) => field.required).length),
              reason: title,
            );
            final seen = phone.tester.getRect(page);
            final box = phone.tester.getRect(_boxes.at(first));
            if (box.top < seen.top || box.bottom > seen.bottom) outOfSight.add(title);
          }
          await phone.follow(const AppDestination.home());
        }
        expect(outOfSight, isEmpty, reason: 'The first empty box stands there with its name and its message.');
      });
    }

    phoneTest('an order of a merchant holds what was typed, and ordering again brings it back', (phone) async {
      await _signIn(phone, merchant);
      final offer = _withQuantity(await _offers(phone));
      final ordered = offer.quantity.min + 1;
      await _openForm(phone, offer);
      await _fill(phone, offer.fields);
      // An Arabic keyboard has other digits.
      final arabic = [for (final digit in '$ordered'.codeUnits) String.fromCharCode(digit + 0x630)].join();
      await phone.type(find.descendant(of: find.byType(QuantityBox), matching: find.byType(EditableText)), arabic);
      await phone.tap('Continue to payment');
      final pay = find.textContaining(RegExp('^Pay ')).hitTestable();
      await phone.sees(pay);
      final total = phone.tester.widget<Text>(pay.first).data!.substring('Pay '.length);
      final reviewed = {
        for (final row in phone.tester.widgetList<ValueRow>(find.byType(ValueRow))) row.name: row.value,
      };
      expect(reviewed['Quantity'], '$ordered');
      // The button lets a tap that comes with the step itself pass: it may be the second one of the step before.
      await phone.look(700);
      await phone.tap(pay);
      await phone.sees('Follow the order', within: const Duration(seconds: 25));
      final orders = phone.container.read(ordersRepositoryProvider);
      final id = int.parse(phone.words.firstWhere((word) => word.startsWith('Order #')).substring('Order #'.length));
      final (:order, :answers) = await orders.merchantOrder(id).then((it) => (order: it.order, answers: it.answers));
      final values = {
        for (final field in offer.fields) field.key: field.type == OrderFieldType.imei ? _imei : field.options.last,
      };
      expect({for (final answer in answers) answer.key: answer.value}, values);
      expect(order.quantity, ordered);
      expect(formatMoney(order.totalPrice), total);

      await LocalBackend.instance.staff('completeOrder', [id, 'CODE-1']);
      await phone.follow(const AppDestination.home());
      await phone.follow(AppDestination.order('$id'));
      await phone.tap('Order again');
      await phone.sees(_boxes);
      await phone.look(800);
      expect(_typed(phone), values);
      expect(_quantity(phone), '$ordered');
    });

    phoneTest('an IMEI typed in Arabic digits into the search reaches the form', (phone) async {
      await _signIn(phone, customer);
      await phone.tester.tap((await phone.sees('Search or enter an IMEI')).first);
      await phone.look();
      await phone.type(find.byType(EditableText).last, _imeiInArabic);
      await phone.tap('Choose a service for it');
      await phone.sees(find.byType(ServiceTile));
      await phone.look(800);
      await phone.tap(find.byType(ServiceTile));
      await phone.tap('Order now');
      await phone.sees('Continue to payment');
      await phone.look(800);
      expect(_typed(phone).values.map(latinDigits), contains(_imei));
    });

    phoneTest('an IMEI that is known goes into the box of the device', (phone) async {
      await _signIn(phone, merchant);
      for (final offer in await _offers(phone)) {
        final asked = offer.fields.where((field) => field.type == OrderFieldType.imei);
        if (asked.length < 2) continue;
        phone.container.read(appRouterProvider).orderAgain(offer.service.id, imei: _imei);
        await phone.sees(_boxes);
        await phone.look(800);
        final device = asked.firstWhere((field) => field.isMainInput, orElse: () => asked.first);
        expect(_typed(phone)[device.key], _imei, reason: offer.service.title);
        await phone.follow(const AppDestination.home());
      }
    });

    phoneTest('a customer who goes back from the payment finds what was typed', (phone) async {
      await _signIn(phone, customer);
      final offer = _withQuantity(await _offers(phone));
      await _openForm(phone, offer);
      await _fill(phone, offer.fields);
      await phone.type(
        find.descendant(of: find.byType(QuantityBox), matching: find.byType(EditableText)),
        '${offer.quantity.min + 1}',
      );
      await _chooseCountry(phone);
      final typed = _typed(phone);
      await phone.tap('Continue to payment');
      await phone.sees('Payment method', within: const Duration(seconds: 20));
      await phone.back();
      await phone.look(800);
      if (find.text('Order now').hitTestable().evaluate().isNotEmpty) await phone.tap('Order now');
      await phone.sees('Continue to payment');
      await phone.look(800);
      expect(_typed(phone), typed);
      expect(_quantity(phone), '${offer.quantity.min + 1}');
    });
  });
}
