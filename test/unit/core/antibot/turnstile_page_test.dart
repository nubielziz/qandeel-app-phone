import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/antibot/turnstile_bridge.dart';
import 'package:imei_hub/core/antibot/turnstile_page.dart';

void main() {
  test('the site key cannot break out of the script', () {
    final page = turnstilePage("key'\"</script><script>alert(1)</script>");

    expect(RegExp('<script').allMatches(page), hasLength(1));
    expect(RegExp('</script>').allMatches(page), hasLength(1));
    expect(page, contains(r"""sitekey: "key'\"\u003c/script>\u003cscript>alert(1)\u003c/script>","""));
  });

  test('the page reaches Cloudflare and nothing else', () {
    final page = turnstilePage('site-key');

    expect(RegExp('''(https?:)?//[^\\s'";]+''').allMatches(page).map((match) => match[0]).toSet(), {
      'https://challenges.cloudflare.com',
      'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit',
    });
    expect(page, contains("default-src 'none'"));
    expect(page, contains('connect-src https://challenges.cloudflare.com;'));
    expect(page, contains('frame-src https://challenges.cloudflare.com;'));
  });

  test('the widget starts no new challenge by itself', () {
    final page = turnstilePage('site-key');

    for (final option in ["retry: 'never'", "'refresh-expired': 'never'", "'refresh-timeout': 'never'"]) {
      expect(page, contains(option));
    }
  });

  test('only the script with the nonce of this page runs', () {
    String nonceOf(String page) => RegExp("script-src 'nonce-([^']+)' https:").firstMatch(page)![1]!;
    final page = turnstilePage('site-key');

    expect(page, contains('<script nonce="${nonceOf(page)}">'));
    expect(page, contains("script.nonce = '${nonceOf(page)}';"));
    expect(nonceOf(turnstilePage('site-key')), isNot(nonceOf(page)));
  });

  test('only the page, its empty frames and Cloudflare load; another secure link opens outside', () {
    TurnstileNavigation at(String url) => turnstileNavigation(url, shopOrigin: 'https://shop.example');

    for (final url in [
      'https://shop.example/',
      'about:blank',
      'about:srcdoc',
      'https://challenges.cloudflare.com/cdn-cgi/challenge-platform/turnstile',
      'https://challenges.cloudflare.com:443/x',
    ]) {
      expect(at(url), TurnstileNavigation.load, reason: url);
    }
    for (final url in [
      'https://www.cloudflare.com/privacypolicy/',
      'https://shop.example/en/account',
      'https://challenges.cloudflare.com.example.com/',
      'https://challenges.cloudflare.com@example.com/',
      'https://challenges.cloudflare.com:8443/',
    ]) {
      expect(at(url), TurnstileNavigation.openOutside, reason: url);
    }
    for (final url in [
      'http://challenges.cloudflare.com/',
      'http://shop.example/',
      'data:text/html,hello',
      'javascript:alert(1)',
      'intent://scan/#Intent;end',
      'mailto:someone@example.com',
      'https:',
      '',
    ]) {
      expect(at(url), TurnstileNavigation.refuse, reason: url);
    }
  });
}
