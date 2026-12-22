import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/legacy_paths.dart';
import 'package:imei_hub/core/links/url_text.dart';
import 'package:imei_hub/core/network/query.dart';

/// The longest site path the `link` of a notification may hold.
const _maxNotificationPathLength = 200;

/// The longest link staff can store (a banner, a home section, a navigation row), a path or a full address.
const _maxStaffLinkLength = 500;

/// The longest pasted link: an emailed token alone can be longer than a site path.
const _maxEmailedLength = 2048;

const _maxSafeInteger = 9007199254740991;

final _language = RegExp(r'^/(?:en|ar)(?=$|[/?#])');
final _dotSegment = RegExp(r'^(?:\.|%2e){1,2}$', caseSensitive: false);
final _unsafeInAddress = RegExp(r'[\s\\\x00-\x1f\x7f-\x9f]');
final _address = RegExp(r'^https?://([^/?#]+)(.*)$', caseSensitive: false);
final _idShape = RegExp(r'^[1-9]\d{0,15}$');
final _numberShape = RegExp(r'^\d{1,12}$');

/// Reads the links of the API, of staff and of emails into destinations of one shop, and writes the addresses of the
/// website that the app hands out.
///
/// A link that could lead somewhere else than it shows is not followed: every reader answers null for it.
final class AppLinks {
  const AppLinks(this.shopOrigin);

  /// `https://host` of the shop (`AppEnvironment.shopOrigin`).
  final String shopOrigin;

  /// Where the `link` of a notification leads; null for no link.
  ///
  /// A site path, with or without the language. A full address is followed only when it is the shop's own: a
  /// notification never sends a person to another site.
  AppDestination? fromPath(String? link) => switch (_fromLink(link, maxPath: _maxNotificationPathLength)) {
    WebPage(:final address) when address.origin != shopOrigin => null,
    final destination => destination,
  };

  /// Where a link staff stored (a banner, a home section, a navigation row) leads: a longer site path than a
  /// notification's, or an `https` address, also of another site.
  AppDestination? fromStaffLink(String? link) => _fromLink(link, maxPath: _maxStaffLinkLength);

  /// The one-time link of an email that a person pasted: sign-in, set password or verify email, with its token.
  ///
  /// Only an address of this shop counts; null for anything else.
  AppDestination? fromEmailedLink(String text) {
    final link = text.trim();
    if (link.length > _maxEmailedLength) return null;
    final destination = _fromAddress(link, maxPath: _maxEmailedLength);
    return switch (destination) {
      SignInLinkDestination() || SetPasswordLinkDestination() || VerifyEmailLinkDestination() => destination,
      _ => null,
    };
  }

  /// The `returnUrl` of a checkout's payment: where the payment page sends the buyer back to.
  Uri paymentReturnAddress(String checkoutToken) =>
      Uri.parse('$shopOrigin/en/checkout/return?token=${Uri.encodeComponent(checkoutToken)}');

  /// The page of a service on the website, to share.
  Uri serviceAddress(String slug) => Uri.parse('$shopOrigin/en/services/${segment(slug)}');

  /// The page of an order on the website, to share: whoever has the address sees the order.
  Uri orderAddress(String trackingToken) => Uri.parse('$shopOrigin/en/account/orders/${segment(trackingToken)}');

  AppDestination? _fromLink(String? link, {required int maxPath}) {
    if (link == null) return null;
    if (link.startsWith('/')) return link.length <= maxPath ? _fromSitePath(link) : null;
    return link.length <= _maxStaffLinkLength ? _fromAddress(link, maxPath: maxPath) : null;
  }

  AppDestination? _fromAddress(String link, {required int maxPath}) {
    if (_unsafeInAddress.hasMatch(link)) return null;
    final match = _address.firstMatch(link);
    // No name or password before the host.
    if (match == null || match[1]!.contains('@')) return null;
    final address = Uri.tryParse(link);
    if (address == null || address.host.isEmpty || address.host.contains('%') || address.port > 65535) return null;
    if (address.origin != shopOrigin) return address.isScheme('https') ? AppDestination.webPage(address) : null;
    // The path as written: `Uri` would already have folded its dot segments.
    final rest = match[2]!;
    final path = rest.startsWith('/') ? rest : '/$rest';
    return path.length <= maxPath ? _fromSitePath(path, written: address) : null;
  }

  /// [link] starts with `/`. [written] is the full address it came in, if any.
  AppDestination? _fromSitePath(String link, {Uri? written}) {
    if (link.startsWith('//') || link.contains(r'\') || controlCharacter.hasMatch(link)) return null;
    var rest = link.replaceFirst(_language, '');
    if (!rest.startsWith('/')) rest = '/$rest';
    if (rest.startsWith('//')) return null;

    final beforeFragment = rest.split('#').first;
    final path = beforeFragment.split('?').first;
    final parts = path.substring(1).split('/');
    if (parts.last.isEmpty) parts.removeLast();
    if (parts.any(_dotSegment.hasMatch)) return null;

    final current = legacySegments(parts) ?? parts;
    final segments = current.map(decodedSegment).nonNulls.toList();
    final query = _query(beforeFragment.substring(path.length));
    if (query == null || segments.length != current.length) return null;

    final destination = _page(segments, query);
    if (destination != null) return destination;
    final page = current.map((part) => '/$part').join();
    final address = written ?? Uri.tryParse('$shopOrigin/en$page${rest.substring(path.length)}');
    return address == null ? null : AppDestination.webPage(address);
  }
}

/// The values of `?a=1&b=2` by name, trimmed and without empty ones; null when one cannot be read.
Map<String, List<String>>? _query(String text) {
  final query = <String, List<String>>{};
  for (final pair in text.replaceFirst('?', '').split('&')) {
    final equals = pair.indexOf('=');
    if (equals < 0) continue;
    final name = percentDecoded(pair.substring(0, equals).replaceAll('+', ' '));
    final value = percentDecoded(pair.substring(equals + 1).replaceAll('+', ' '))?.trim();
    if (name == null || value == null) return null;
    if (value.isNotEmpty) (query[name] ??= []).add(value);
  }
  return query;
}

/// The app's page at these segments, or null when it has none.
AppDestination? _page(List<String> segments, Map<String, List<String>> query) {
  if (segments.any((segment) => segment.isEmpty)) return null;
  String? first(String name) => query[name]?.first;
  List<String> all(String name) => {...?query[name]}.toList();
  final token = first('token');

  AppDestination service(String slug) => AppDestination.service(slug, quantity: _number(first('quantity')));

  return switch (segments) {
    [] => const AppDestination.home(),
    ['services'] => AppDestination.services(
      search: first('q'),
      categories: all('category'),
      types: all('type'),
      brands: all('brand'),
      networks: all('network'),
      countries: [for (final code in all('country')) code.toUpperCase()],
      minPrice: _number(first('min')),
      maxPrice: _number(first('max')),
      inStockOnly: first('stock') == '1',
      sort: first('sort'),
    ),
    ['services' || 'quick-view', final slug] => service(slug),
    ['checkout'] => switch (first('service')) {
      final slug? => service(slug),
      null => null,
    },
    ['checkout', 'return'] => token == null ? null : AppDestination.checkoutReturn(token),
    ['checkout', 'resume'] => token == null ? null : AppDestination.checkoutResume(token),
    ['checkout', final session] => AppDestination.checkoutSession(session),
    ['help'] => AppDestination.helpCentre(search: first('q'), category: first('category')),
    ['help', final slug] => AppDestination.helpArticle(slug),
    ['pages', final slug] => AppDestination.sitePage(slug),
    ['support'] => AppDestination.support(order: first('order')),
    ['support', 'tickets', final ticket] => AppDestination.guestTicket(ticket),
    ['sign-in'] => token == null ? const AppDestination.signIn() : AppDestination.signInLink(token),
    ['sign-up'] => const AppDestination.signUp(),
    ['forgot-password'] => const AppDestination.forgotPassword(),
    ['become-a-merchant'] => const AppDestination.becomeMerchant(),
    ['set-password'] => token == null ? null : AppDestination.setPasswordLink(token),
    ['verify-email'] => token == null ? null : AppDestination.verifyEmailLink(token),
    ['account', ...final rest] => _accountPage(rest, first),
    _ => null,
  };
}

/// The page below `/account`.
AppDestination? _accountPage(List<String> segments, String? Function(String name) first) => switch (segments) {
  [] => const AppDestination.account(),
  ['orders'] => const AppDestination.orders(),
  ['orders', final id] => AppDestination.order(id),
  ['wallet'] => AppDestination.wallet(returnedTopUp: _id(first('topUp'))),
  ['wallet', 'add-funds'] => const AppDestination.addFunds(),
  ['wallet', 'top-ups', final id] => _record(id, AppDestination.topUp),
  ['invoices'] => const AppDestination.invoices(),
  ['invoices', final id] => _record(id, AppDestination.invoice),
  ['notifications'] => const AppDestination.notifications(),
  ['support'] => const AppDestination.tickets(),
  ['support', 'new'] => AppDestination.newTicket(order: _id(first('order'))),
  ['support', final id] => _record(id, AppDestination.ticket),
  ['settings'] => const AppDestination.settings(),
  ['settings', 'security'] => const AppDestination.security(),
  ['settings', 'notifications'] => const AppDestination.notificationPreferences(),
  ['settings', 'api-keys'] => const AppDestination.apiKeys(),
  ['settings', 'privacy'] => const AppDestination.privacy(),
  ['telegram'] => const AppDestination.telegram(),
  _ => null,
};

AppDestination? _record(String text, AppDestination Function(int id) page) => switch (_id(text)) {
  final id? => page(id),
  null => null,
};

/// A record id: a whole number above zero that survives JSON.
int? _id(String? text) {
  if (text == null || !_idShape.hasMatch(text)) return null;
  final id = int.parse(text);
  return id <= _maxSafeInteger ? id : null;
}

int? _number(String? text) => text != null && _numberShape.hasMatch(text) ? int.parse(text) : null;
