import 'package:cookie_jar/cookie_jar.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/url_text.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

/// The cookies of the API, kept in the secure store.
///
/// The API's session is an HttpOnly cookie. Next to it lives a readable CSRF cookie whose name tells the account's family.
final class SessionCookies {
  SessionCookies({required SecureStore store, required this.apiBase}) : _storage = _SecureCookieStorage(store);

  static const _csrfClient = 'csrf_token_client';
  static const _csrfStore = 'csrf_token_store';

  /// The cookie that proves this app asked for an emailed link. It has to outlive a sign-out, or a sign-up link that is pasted
  /// later would not apply its form.
  static const _linkBrowser = 'gsm_store_link';

  final Uri apiBase;
  final _SecureCookieStorage _storage;
  late final CookieJar jar = _SessionJar(storage: _storage);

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

  /// Takes the session off the device, but this run of the app still has it for the call that ends it at the server: an app
  /// that is closed during that call starts signed out. Call [clearSession] afterwards.
  Future<void> clearStored() async {
    // Any answer that sets a cookie would store the session again.
    _storage.isPaused = true;
    try {
      await SessionCookies(store: _storage.store, apiBase: apiBase).clearSession();
    } on StorageFailure {
      // A locked device: `clearSession` tries again.
    }
  }

  /// Forgets the session. The link cookie stays.
  Future<void> clearSession() async {
    _remembered = null;
    _storage.isPaused = false;
    final kept = [
      for (final cookie in await jar.loadForRequest(apiBase))
        if (cookie.name.endsWith(_linkBrowser)) cookie,
    ];
    await jar.deleteAll();
    if (kept.isNotEmpty) await jar.saveFromResponse(apiBase, kept);
  }

  /// The value of each cookie, decoded; one that cannot be decoded is used as it stands, as on the website.
  Future<Map<String, String>> _byName() async {
    final cookies = await jar.loadForRequest(apiBase);
    return {
      for (final cookie in cookies)
        if (cookie.value.isNotEmpty) cookie.name: percentDecoded(cookie.value) ?? cookie.value,
    };
  }
}

/// A jar for which a damaged record is no record.
final class _SessionJar extends PersistCookieJar {
  _SessionJar({super.storage});

  @override
  Future<List<Cookie>> loadForRequest(Uri uri) async {
    try {
      return await super.loadForRequest(uri);
    } on StorageFailure {
      rethrow;
    } catch (_) {
      // Whatever went wrong inside the record: the package has deleted it by now.
      return super.loadForRequest(uri);
    }
  }
}

/// The records of the jar in the secure store. A change the store refuses only costs the next start of the app: until then the
/// jar has its cookies in memory, so no answer of the API is lost for it.
final class _SecureCookieStorage implements Storage {
  _SecureCookieStorage(this.store);

  static const _prefix = 'cookies.';
  final SecureStore store;

  /// While true, changes stay in the jar's memory.
  bool isPaused = false;

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {}

  @override
  Future<String?> read(String key) => store.read('$_prefix$key');

  @override
  Future<void> write(String key, String value) async {
    if (!isPaused) await _tried(store.write('$_prefix$key', value));
  }

  @override
  Future<void> delete(String key) => _tried(store.delete('$_prefix$key'));

  @override
  Future<void> deleteAll(List<String> keys) async {
    for (final key in keys) {
      await delete(key);
    }
  }

  Future<void> _tried(Future<void> change) async {
    try {
      await change;
    } on StorageFailure {
      // See above.
    }
  }
}
