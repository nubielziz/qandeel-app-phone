import 'package:cookie_jar/cookie_jar.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

/// The cookies of the API, kept in the secure store.
///
/// The API's session is an HttpOnly cookie. Next to it lives a readable CSRF cookie whose name tells the account's family.
final class SessionCookies {
  SessionCookies({required SecureStore store, required this.apiBase})
    : jar = PersistCookieJar(storage: _SecureCookieStorage(store));

  static const _csrfClient = 'csrf_token_client';
  static const _csrfStore = 'csrf_token_store';

  /// The cookie that proves this app asked for an emailed link. It has to outlive a sign-out, or a sign-up link that is pasted
  /// later would not apply its form.
  static const _linkBrowser = 'gsm_store_link';

  final Uri apiBase;
  final CookieJar jar;

  /// The token of the last `X-CSRF-Token` header, for an answer that sets no cookie.
  String? _remembered;

  void remember(String? token) {
    if (token != null && token.isNotEmpty) _remembered = token;
  }

  /// The CSRF token to send, or null without a session.
  Future<String?> csrfToken() async {
    final cookies = await _byName();
    return cookies[_csrfClient] ?? cookies[_csrfStore] ?? _remembered;
  }

  /// The family of the session, or null when there is none. Once the account is read, its rank is the truth.
  Future<AccountFamily?> family() async {
    final cookies = await _byName();
    if (cookies.containsKey(_csrfClient)) return AccountFamily.client;
    if (cookies.containsKey(_csrfStore)) return AccountFamily.store;
    return null;
  }

  /// Forgets the session. The link cookie stays.
  Future<void> clearSession() async {
    _remembered = null;
    final kept = [
      for (final cookie in await jar.loadForRequest(apiBase))
        if (cookie.name.endsWith(_linkBrowser)) cookie,
    ];
    await jar.deleteAll();
    if (kept.isNotEmpty) await jar.saveFromResponse(apiBase, kept);
  }

  Future<Map<String, String>> _byName() async {
    final cookies = await jar.loadForRequest(apiBase);
    return {
      for (final cookie in cookies)
        if (cookie.value.isNotEmpty) cookie.name: Uri.decodeComponent(cookie.value),
    };
  }
}

final class _SecureCookieStorage implements Storage {
  const _SecureCookieStorage(this._store);

  static const _prefix = 'cookies.';
  final SecureStore _store;

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {}

  @override
  Future<String?> read(String key) => _store.read('$_prefix$key');

  @override
  Future<void> write(String key, String value) => _store.write('$_prefix$key', value);

  @override
  Future<void> delete(String key) => _store.delete('$_prefix$key');

  @override
  Future<void> deleteAll(List<String> keys) async {
    for (final key in keys) {
      await delete(key);
    }
  }
}
