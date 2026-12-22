import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/app_link.dart';

const links = AppLinks('https://shop.example.com');

AppDestination web(String address) => AppDestination.webPage(Uri.parse(address));

void main() {
  group('fromPath refuses', () {
    const refused = {
      'no link': null,
      'an empty text': '',
      'a protocol-relative address': '//evil.test',
      'a scheme': 'javascript:alert(1)',
      'a data address': 'data:text/html,<b>x</b>',
      'plain http': 'http://evil.test/account',
      'plain http of the shop itself': 'http://shop.example.com/en/account',
      'a backslash after the slash': r'/\evil.test',
      'a backslash inside the path': r'/account\orders',
      'a newline': '/account/orders\n',
      'a tab': '/account\t/orders',
      'a NUL': '/account/\u0000orders',
      'a DEL': '/account/\u007forders',
      'a relative path': 'account/orders',
      'a protocol-relative address behind a language': '/en//evil.test',
      'the same behind the old Arabic language': '/ar//evil.test',
      'a dot segment': '/account/../merchant/orders',
      'an encoded dot segment': '/account/%2e%2e/orders',
      'an encoded dot segment in capitals': '/account/%2E%2E/orders',
      'a single dot segment': '/account/./orders',
      'a dot segment in an old portal address': '/merchant/../account/orders',
      'a dot segment in place of an id': '/merchant/orders/..',
      'a broken escape in a path': '/pages/100%',
      'a broken escape in a query': '/sign-in?token=%zz',
      'an escape that is no text': '/help/%FF',
      'an escaped control character': '/sign-in?token=a%0Ab',
      'an escaped slash in a slug': '/pages/a%2Fb',
      'an escaped backslash in a slug': '/pages/a%5Cb',
    };
    refused.forEach((name, link) {
      test(name, () {
        expect(links.fromPath(link), isNull);
        expect(links.fromStaffLink(link), isNull);
      });
    });
  });

  test('fromPath refuses an address of another site, which only a link staff stored may name', () {
    const elsewhere = [
      'https://x.example/account',
      'https://example.com/offer?a=1',
      'https://shop.example.com.evil.test/',
      'https://shop.example.com:8443/en',
    ];
    for (final link in elsewhere) {
      expect(links.fromPath(link), isNull, reason: link);
      expect(links.fromStaffLink(link), web(link), reason: link);
    }
  });

  group('the length of a site path', () {
    String path(int length) => '/pages/${'a' * (length - 7)}';
    AppDestination page(int length) => AppDestination.sitePage('a' * (length - 7));
    const shop = 'https://shop.example.com';

    test('is at most 200 in a notification, also inside a full address of the shop', () {
      for (final prefix in ['', shop]) {
        expect(links.fromPath('$prefix${path(200)}'), page(200), reason: prefix);
        expect(links.fromPath('$prefix${path(201)}'), isNull, reason: prefix);
      }
    });

    test('is at most 500 in a link staff stored', () {
      expect(links.fromStaffLink(path(201)), page(201));
      expect(links.fromStaffLink(path(500)), page(500));
      expect(links.fromStaffLink(path(501)), isNull);
    });

    test('counts with the host in a full address staff stored', () {
      final longest = 500 - shop.length;
      expect(links.fromStaffLink('$shop${path(longest)}'), page(longest));
      expect(links.fromStaffLink('$shop${path(longest + 1)}'), isNull);
    });
  });

  group('fromPath and the language', () {
    test('a path means the same with and without it', () {
      expect(links.fromPath('/account/orders'), const AppDestination.orders());
      expect(links.fromPath('/en/account/orders'), const AppDestination.orders());
      expect(links.fromPath('/ar/account/orders'), const AppDestination.orders());
      for (final home in ['/', '/en', '/ar', '/en?x=1', '/ar?x=1#top', '/en/']) {
        expect(links.fromPath(home), const AppDestination.home(), reason: home);
      }
    });

    test('a longer first segment is no language', () {
      expect(links.fromPath('/english'), web('https://shop.example.com/en/english'));
      expect(links.fromPath('/arabic/news'), web('https://shop.example.com/en/arabic/news'));
    });

    test('a fragment and one trailing slash change nothing', () {
      expect(links.fromPath('/account/settings/security#must-change-password'), const AppDestination.security());
      expect(links.fromPath('/account/orders/'), const AppDestination.orders());
    });
  });

  group('every page', () {
    const pages = <String, AppDestination>{
      '/': AppDestination.home(),
      '/services': AppDestination.services(),
      '/services/imei-unlock': AppDestination.service('imei-unlock'),
      '/services/imei-unlock?quantity=5': AppDestination.service('imei-unlock', quantity: 5),
      '/quick-view/imei-unlock': AppDestination.service('imei-unlock'),
      '/checkout?service=imei-unlock': AppDestination.service('imei-unlock'),
      '/checkout?service=imei-unlock&quantity=25&utm_source=mail': AppDestination.service('imei-unlock', quantity: 25),
      '/checkout?service=imei-unlock&quantity=many': AppDestination.service('imei-unlock'),
      '/checkout/abc_DEF-1234567890': AppDestination.checkoutSession('abc_DEF-1234567890'),
      '/checkout/return?token=abc': AppDestination.checkoutReturn('abc'),
      '/checkout/resume?token=abc': AppDestination.checkoutResume('abc'),
      '/help': AppDestination.helpCentre(),
      '/help?q=how+to&category=Orders%20%26%20IMEI': AppDestination.helpCentre(
        search: 'how to',
        category: 'Orders & IMEI',
      ),
      '/help/how-to-order': AppDestination.helpArticle('how-to-order'),
      '/pages/terms': AppDestination.sitePage('terms'),
      '/pages/caf%C3%A9': AppDestination.sitePage('café'),
      '/pages/café': AppDestination.sitePage('café'),
      '/support': AppDestination.support(),
      '/support?order=abc_DEF': AppDestination.support(order: 'abc_DEF'),
      '/support/tickets/abc_DEF': AppDestination.guestTicket('abc_DEF'),
      '/sign-in': AppDestination.signIn(),
      '/sign-in?next=/en/account': AppDestination.signIn(),
      '/sign-in?token=': AppDestination.signIn(),
      '/sign-up': AppDestination.signUp(),
      '/forgot-password': AppDestination.forgotPassword(),
      '/become-a-merchant': AppDestination.becomeMerchant(),
      '/sign-in?token=abc': AppDestination.signInLink('abc'),
      '/set-password?token=abc': AppDestination.setPasswordLink('abc'),
      '/verify-email?token=abc': AppDestination.verifyEmailLink('abc'),
      '/account': AppDestination.account(),
      '/account/orders': AppDestination.orders(),
      '/account/orders/7': AppDestination.order('7'),
      '/account/orders/t_abc-123': AppDestination.order('t_abc-123'),
      '/account/wallet': AppDestination.wallet(),
      '/account/wallet?topUp=42': AppDestination.wallet(returnedTopUp: 42),
      '/account/wallet/add-funds': AppDestination.addFunds(),
      '/account/wallet/top-ups/12': AppDestination.topUp(12),
      '/account/invoices': AppDestination.invoices(),
      '/account/invoices/17': AppDestination.invoice(17),
      '/account/notifications': AppDestination.notifications(),
      '/account/support': AppDestination.tickets(),
      '/account/support/5': AppDestination.ticket(5),
      '/account/support/new': AppDestination.newTicket(),
      '/account/support/new?order=12': AppDestination.newTicket(order: 12),
      '/account/support/new?order=7&order=8': AppDestination.newTicket(order: 7),
      '/account/settings': AppDestination.settings(),
      '/account/settings/security': AppDestination.security(),
      '/account/settings/notifications': AppDestination.notificationPreferences(),
      '/account/settings/api-keys': AppDestination.apiKeys(),
      '/account/settings/privacy': AppDestination.privacy(),
      '/account/telegram': AppDestination.telegram(),
    };
    pages.forEach((link, destination) {
      test(link, () => expect(links.fromPath(link), destination));
    });

    test('the service list keeps the filters of its address', () {
      expect(
        links.fromPath(
          '/services?q=samsung+frp&category=4-carrier-unlock&type=imei&type=server&brand=Apple&brand=Apple&brand=Samsung'
          '&network=Vodafone&country=jo&min=5&max=20&stock=1&sort=popular&page=2',
        ),
        const AppDestination.services(
          search: 'samsung frp',
          categories: ['4-carrier-unlock'],
          types: ['imei', 'server'],
          brands: ['Apple', 'Samsung'],
          networks: ['Vodafone'],
          countries: ['JO'],
          minPrice: 5,
          maxPrice: 20,
          inStockOnly: true,
          sort: 'popular',
        ),
      );
      expect(links.fromPath('/services?q=+&stock=yes&min=-1&max=1.5&type='), const AppDestination.services());
    });

    test('an order number that is not a positive whole number is left out', () {
      for (final value in ['', '0', '-3', '1.5', '12abc', 't_4056k559090000000000', '99999999999999999']) {
        expect(links.fromPath('/account/support/new?order=$value'), const AppDestination.newTicket(), reason: value);
      }
    });

    test('a top-up that is not a positive whole number is left out', () {
      for (final value in ['', '0', '-3', '1.5', 'abc', '99999999999999999']) {
        expect(links.fromPath('/account/wallet?topUp=$value'), const AppDestination.wallet(), reason: value);
      }
    });

    test('a page the app does not have opens on the website', () {
      const paths = [
        '/unsubscribe?token=abc',
        '/account/services/9',
        '/account/tickets/42',
        '/account/invoices/abc',
        '/account/support/0',
        '/account/wallet/top-ups/99999999999999999',
        '/services/a/b',
        '/services//x',
        '/checkout',
        '/checkout/return',
        '/checkout/resume',
        '/set-password',
        '/verify-email',
        '/merchants/orders',
        '/merchantx#top',
      ];
      for (final path in paths) {
        expect(links.fromPath(path), web('https://shop.example.com/en$path'), reason: path);
        expect(links.fromPath('/en$path'), web('https://shop.example.com/en$path'), reason: path);
      }
    });
  });

  group('old addresses', () {
    const moved = <String, AppDestination>{
      '/merchant': AppDestination.account(),
      '/merchant/services': AppDestination.services(),
      '/account/services': AppDestination.services(),
      '/merchant/orders/5': AppDestination.order('5'),
      '/merchant/wallet/top-up': AppDestination.addFunds(),
      '/merchant/support/new?order=7': AppDestination.newTicket(order: 7),
      '/merchant/support/42': AppDestination.ticket(42),
      '/merchant/settings/verification': AppDestination.settings(),
      '/merchant/webhooks/12/deliveries': AppDestination.apiKeys(),
      '/merchant/register': AppDestination.becomeMerchant(),
      '/merchant/set-password?token=abc': AppDestination.setPasswordLink('abc'),
      '/merchant/verify-email?token=abc': AppDestination.verifyEmailLink('abc'),
      '/merchant/orders/%2Fevil.test': AppDestination.account(),
      '/merchant//evil.test': AppDestination.account(),
      '/merchant/nowhere/at/all': AppDestination.account(),
      '/account/tickets': AppDestination.tickets(),
      '/account/tickets/new?order=7': AppDestination.newTicket(order: 7),
      '/track': AppDestination.orders(),
      '/track/abc_DEF-123?x=1': AppDestination.order('abc_DEF-123'),
    };
    moved.forEach((link, destination) {
      test(link, () {
        expect(links.fromPath(link), destination);
        expect(links.fromPath('/en$link'), destination);
        expect(links.fromPath('/ar$link'), destination);
      });
    });
  });

  group('a full address', () {
    test('of the shop is read like a path', () {
      expect(links.fromPath('https://shop.example.com'), const AppDestination.home());
      expect(links.fromPath('https://SHOP.example.com:443/en/account/orders'), const AppDestination.orders());
      expect(links.fromPath('https://shop.example.com?x=1'), const AppDestination.home());
      expect(links.fromPath('https://shop.example.com/merchant/orders'), const AppDestination.orders());
      expect(links.fromPath('https://shop.example.com/unsubscribe'), web('https://shop.example.com/unsubscribe'));
    });

    test('of another site may be as long as the longest link staff can store', () {
      String address(int length) => 'https://example.com/${'a' * (length - 20)}';
      expect(links.fromStaffLink(address(500)), web(address(500)));
      expect(links.fromStaffLink(address(501)), isNull);
    });

    test('that could mislead or cannot be read is refused', () {
      const refused = [
        'https://user:pass@example.com',
        'https://shop.example.com@evil.test/',
        'https://@example.com',
        r'https://shop.example.com\@evil.test/',
        'https://example.com/a b',
        ' https://example.com',
        'https://',
        'https:/example.com',
        'https:example.com',
        'https://%',
        'https://example.com:99999/',
        'ftp://example.com/x',
        'mailto:someone@example.com',
        'https://shop.example.com/en/x/../account',
        'https://shop.example.com//evil.test',
        'https://shop.example.com/pages/%zz',
      ];
      for (final link in refused) {
        expect(links.fromPath(link), isNull, reason: link);
        expect(links.fromStaffLink(link), isNull, reason: link);
      }
    });

    test('of a shop on plain http, as in development, is read', () {
      const local = AppLinks('http://localhost:5175');
      expect(local.fromPath('http://localhost:5175/en/account'), const AppDestination.account());
      expect(local.fromPath('http://localhost:9999/en/account'), isNull);
    });
  });

  group('fromEmailedLink', () {
    test('reads the three emailed links, with and without the language', () {
      for (final prefix in ['', '/en']) {
        final base = 'https://shop.example.com$prefix';
        expect(links.fromEmailedLink('$base/sign-in?token=abc'), const AppDestination.signInLink('abc'));
        expect(links.fromEmailedLink('$base/set-password?token=abc'), const AppDestination.setPasswordLink('abc'));
        expect(links.fromEmailedLink('$base/verify-email?token=abc'), const AppDestination.verifyEmailLink('abc'));
      }
    });

    test('trims the pasted text and reads the old portal addresses', () {
      expect(
        links.fromEmailedLink('  https://shop.example.com/merchant/set-password?token=abc \n'),
        const AppDestination.setPasswordLink('abc'),
      );
    });

    test('decodes the token once', () {
      expect(
        links.fromEmailedLink('https://shop.example.com/sign-in?token=a%2Bb%3D%2541'),
        const AppDestination.signInLink('a+b=%41'),
      );
    });

    test('takes a token longer than a site path may be', () {
      final token = 't' * 512;
      expect(
        links.fromEmailedLink('https://shop.example.com/en/verify-email?token=$token'),
        AppDestination.verifyEmailLink(token),
      );
      expect(links.fromEmailedLink('https://shop.example.com/en/verify-email?token=${'t' * 2048}'), isNull);
    });

    test('gives null for anything else', () {
      const refused = [
        '',
        'token=abc',
        '/en/sign-in?token=abc',
        'https://evil.test/en/sign-in?token=abc',
        'http://shop.example.com/en/sign-in?token=abc',
        'https://shop.example.com/en/sign-in',
        'https://shop.example.com/en/account/orders',
        'https://shop.example.com/en/checkout/resume?token=abc',
        'https://shop.example.com/en/sign-in?token=%',
        'Sign in: https://shop.example.com/en/sign-in?token=abc',
      ];
      for (final text in refused) {
        expect(links.fromEmailedLink(text), isNull, reason: text);
      }
    });
  });

  test('the return of an online top-up keeps the top-up', () {
    expect(
      links.fromPath('https://shop.example.com/account/wallet?topUp=42'),
      const AppDestination.wallet(returnedTopUp: 42),
    );
  });

  group('the addresses the app hands out', () {
    test('a payment returns to the shop with the checkout token', () {
      final address = links.paymentReturnAddress('abc_DEF-123');
      expect(address.toString(), 'https://shop.example.com/en/checkout/return?token=abc_DEF-123');
      expect(links.fromPath(address.toString()), const AppDestination.checkoutReturn('abc_DEF-123'));
    });

    test('a service is shared as its page', () {
      final address = links.serviceAddress('unlock a&b');
      expect(address.toString(), 'https://shop.example.com/en/services/unlock%20a%26b');
      expect(links.fromPath(address.toString()), const AppDestination.service('unlock a&b'));
    });

    test('an order is shared as the page of its token', () {
      final address = links.orderAddress('abc_DEF-123');
      expect(address.toString(), 'https://shop.example.com/en/account/orders/abc_DEF-123');
      expect(links.fromPath(address.toString()), const AppDestination.order('abc_DEF-123'));
    });
  });

  test('no destination writes its token or address', () {
    const secret = 'secret-token';
    final destinations = [
      links.fromPath('/sign-in?token=$secret'),
      links.fromPath('/checkout/$secret'),
      links.fromPath('/support/tickets/$secret'),
      links.fromPath('/unsubscribe?token=$secret'),
    ];
    for (final destination in destinations) {
      expect(destination, isNotNull);
      expect(destination.toString(), isNot(contains(secret)));
    }
  });
}
