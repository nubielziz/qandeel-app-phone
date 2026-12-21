import 'package:imei_hub/core/links/url_text.dart';

// Old portal, ticket list and tracking addresses, which stored notifications and sent emails still hold. `:name` is one
// segment and `*` is any number of them. The first row that matches wins: a fixed last segment stands before the
// parameter that would also take it, and the catch-all is last.
const _rows = [
  ('merchant', 'account'),
  ('merchant/services', 'services'),
  ('merchant/services/:id', 'account/services/:id'),
  ('merchant/orders', 'account/orders'),
  ('merchant/orders/:id', 'account/orders/:id'),
  ('merchant/wallet', 'account/wallet'),
  ('merchant/wallet/top-up', 'account/wallet/add-funds'),
  ('merchant/invoices', 'account/invoices'),
  ('merchant/invoices/:id', 'account/invoices/:id'),
  ('merchant/api-keys', 'account/settings/api-keys'),
  ('merchant/webhooks/*', 'account/settings/api-keys'),
  ('merchant/referrals', 'account'),
  ('merchant/notifications', 'account/notifications'),
  ('merchant/support', 'account/support'),
  ('merchant/support/new', 'account/support/new'),
  ('merchant/support/:id', 'account/support/:id'),
  ('merchant/settings', 'account/settings'),
  ('merchant/settings/security', 'account/settings/security'),
  ('merchant/settings/notifications', 'account/settings/notifications'),
  ('merchant/settings/verification', 'account/settings'),
  ('merchant/set-password', 'set-password'),
  ('merchant/verify-email', 'verify-email'),
  ('merchant/register', 'become-a-merchant'),
  ('account/services', 'services'),
  ('account/tickets', 'account/support'),
  ('account/tickets/new', 'account/support/new'),
  ('track', 'account/orders'),
  ('track/:token', 'account/orders/:token'),
  ('merchant/*', 'account'),
];

/// The path segments of the page that replaced an old address, or null when the address is not an old one.
///
/// Segments are taken and given as written, without the language.
List<String>? legacySegments(List<String> segments) {
  for (final (from, to) in _rows) {
    final values = _match(from.split('/'), segments);
    if (values != null) return [for (final part in to.split('/')) values[part] ?? part];
  }
  return null;
}

Map<String, String>? _match(List<String> pattern, List<String> segments) {
  final values = <String, String>{};
  for (final (index, part) in pattern.indexed) {
    if (part == '*') return values;
    if (index >= segments.length) return null;
    final segment = segments[index];
    if (part.startsWith(':')) {
      // A segment that could leave its page is no parameter.
      if (segment.isEmpty || decodedSegment(segment) == null) return null;
      values[part] = segment;
    } else if (segment != part) {
      return null;
    }
  }
  return segments.length == pattern.length ? values : null;
}
