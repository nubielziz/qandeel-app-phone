import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/features/shop/data/shop_config_dto.dart';
import 'package:imei_hub/features/shop/domain/contact_link.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';
import 'package:imei_hub/features/shop/domain/shop_menu.dart';

import '../../../support/contract.dart';

/// The settings of the contract's example, changed by [patch].
ShopConfig _config(Json patch) =>
    ShopConfigDto.fromJson({...contractRoute('GET', '/store/v1/config').example! as Json, ...patch})
        .toDomain(AppLinks('https://shop.example'));

Json _item(String kind, [Json patch = const {}]) => {
  'kind': kind,
  'serviceType': null,
  'text': null,
  'href': null,
  'label': null,
  ...patch,
};

List<ShopMenuItem> _menu(List<Json> items) => _config({'nav': items}).menu;

void main() {
  group('the label', () {
    test('keeps the words as typed and writes the colour in lower case', () {
      final label = ShopLabel.of('  Hot deal ', '#16A34A')!;
      expect((label.text, label.color), ('Hot deal', '#16a34a'));
      expect(ShopLabel.of('Скидка', '#16a34a')?.text, 'Скидка');
    });

    test('has 1 to 16 characters, an emoji counting as one', () {
      expect(ShopLabel.of('🔥' * 16, '#000000'), isNotNull);
      for (final text in ['', '  ', 'A' * 17, '🔥' * 17]) {
        expect(ShopLabel.of(text, '#000000'), isNull, reason: text);
      }
    });

    test('needs a colour of six hex digits', () {
      for (final color in ['', '#fff', '#e11d4', '#e11d488', 'e11d48', '#e11d4g', ' #e11d48', '#e11d48 ', 'red']) {
        expect(ShopLabel.of('HOT', color), isNull, reason: color);
      }
    });

    test('is written in the ink with the better contrast', () {
      const black = ['#ffffff', '#16a34a', '#f59e0b', '#777777'];
      const white = ['#000000', '#e11d48', '#7c3aed', '#2563eb', '#757575'];
      expect([
        for (final color in [...black, ...white])
          if (ShopLabel.of('x', color)!.isTextBlack) color,
      ], black);
    });
  });

  group('the service types on show', () {
    List<ServiceType> types(List<String> sent) => _config({'serviceTypes': sent}).serviceTypes;

    test('come in the shop\'s order, each once, without those the app does not know', () {
      expect(types(['remote', 'rent', 'imei', 'imei', 'hologram', 'file', 'server']), [
        ServiceType.imei,
        ServiceType.server,
        ServiceType.rent,
        ServiceType.file,
        ServiceType.remote,
      ]);
      expect(types(['rent']), [ServiceType.rent]);
    });

    test('are the usual four when the app knows none of them', () {
      for (final sent in [
        <String>[],
        ['hologram'],
      ]) {
        expect(types(sent), [ServiceType.imei, ServiceType.server, ServiceType.file, ServiceType.remote]);
      }
    });
  });

  group('the contact links', () {
    List<ContactLink> links({String? telegram, String? facebook, String? email, String? phone}) => _config({
      'contact': {'telegram': telegram, 'facebook': facebook, 'email': email, 'phone': phone},
    }).contact;

    test('open the chat, the page, the mail app and the dialler, in this order', () {
      final all = links(
        phone: '+962 7 9000-0000',
        email: 'help@example.test',
        facebook: 'https://www.facebook.com/example',
        telegram: ' https://t.me/example ',
      );
      expect(all.map((link) => link.kind), ContactKind.values);
      expect(all.map((link) => '${link.address}'), [
        'https://t.me/example',
        'https://www.facebook.com/example',
        'mailto:help@example.test',
        'tel:+962790000000',
      ]);
      expect(all.last.text, '+962 7 9000-0000');
    });

    test('leave out what is missing or not safe to open', () {
      expect(links(), isEmpty);
      expect(links(telegram: '', email: ' ', phone: ''), isEmpty);
      for (final address in ['http://t.me/x', 'javascript:alert(1)', '//t.me/x', 't.me/x', 'https://']) {
        expect(
          links(telegram: address, facebook: address),
          isEmpty,
          reason: address,
        );
      }
      expect(links(email: 'not an email', phone: 'call me'), isEmpty);
      expect(links(email: 'a@b.test<script>', phone: '+'), isEmpty);
    });
  });

  group('the menu', () {
    test('is the shop\'s own row when staff arranged none', () {
      final config = _config({
        'nav': null,
        'serviceTypes': ['file', 'imei'],
        'helpCenter': true,
      });
      expect(config.menu.map((item) => item.destination), const [
        ServicesDestination(types: ['imei']),
        ServicesDestination(types: ['file']),
        OrdersDestination(),
        HelpCentreDestination(),
        SupportDestination(),
      ]);
      expect(config.menu.every((item) => item.text == null && item.label == null), isTrue);
      final withoutHelp = _config({
        'nav': null,
        'serviceTypes': ['imei'],
        'helpCenter': false,
      });
      expect(withoutHelp.menu.map((item) => item.kind), [
        ShopMenuKind.serviceType,
        ShopMenuKind.orders,
        ShopMenuKind.support,
      ]);
    });

    test('is staff\'s list in its order, with their words and labels', () {
      final menu = _menu([
        _item('support', {'text': '  Talk to us '}),
        _item('type', {
          'serviceType': 'rent',
          'label': {'text': 'HOT', 'color': '#E11D48'},
        }),
        _item('orders', {'text': '   '}),
        _item('help', {'serviceType': 'imei', 'href': '/services'}),
        _item('link', {'text': 'Offers', 'href': '/services?sort=newest'}),
      ]);
      expect(menu.map((item) => (item.kind, item.serviceType, item.text, item.destination)), [
        (ShopMenuKind.support, null, 'Talk to us', const SupportDestination()),
        (ShopMenuKind.serviceType, ServiceType.rent, null, const ServicesDestination(types: ['rent'])),
        (ShopMenuKind.orders, null, null, const OrdersDestination()),
        (ShopMenuKind.help, null, null, const HelpCentreDestination()),
        (ShopMenuKind.link, null, 'Offers', const ServicesDestination(sort: 'newest')),
      ]);
      expect(menu[1].label, ShopLabel.of('HOT', '#e11d48'));
    });

    test('leaves out what the app cannot open, and can then be empty', () {
      expect(_menu([]), isEmpty);
      expect(
        _menu([
          _item('cart'),
          _item('type'),
          _item('type', {'serviceType': 'hologram'}),
          _item('link', {'href': '/services'}),
          _item('link', {'text': ' ', 'href': '/services'}),
          _item('link', {'text': 'No address'}),
          _item('link', {'text': 'Not safe', 'href': 'javascript:alert(1)'}),
          _item('link', {'text': 'Plain http', 'href': 'http://example.com'}),
          _item('link', {'text': 'Credentials', 'href': 'https://user:pass@example.com/'}),
        ]),
        isEmpty,
      );
    });

    test('keeps an item whose label does not fit, without the label', () {
      final [item] = _menu([
        _item('orders', {
          'label': {'text': 'NEW', 'color': 'green'},
        }),
      ]);
      expect(item.label, isNull);
    });
  });

  test('staff\'s names of categories are trimmed, and an empty one is none', () {
    final chosen = _config({
      'topCategories': [
        for (final title in ['  Samsung tools ', '   ', null]) {'categoryId': 9, 'title': title, 'label': null},
      ],
    }).chosenCategories;
    expect(chosen.map((choice) => choice.title), ['Samsung tools', null, null]);
  });
}
