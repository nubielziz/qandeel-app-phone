import 'dart:convert';
import 'dart:math';

/// The JavaScript channel the page posts its events to, one JSON object per message.
const turnstileChannel = 'HumanCheck';

/// The script that asks the widget on the page for a new token.
const turnstileResetScript = 'resetCheck()';

/// The page that holds Cloudflare's widget for [siteKey] and nothing else.
///
/// Its policy lets only Cloudflare's address and the page's own script, named by a fresh nonce, run. The widget styles
/// itself, so inline styles are allowed.
String turnstilePage(String siteKey) {
  final random = Random.secure();
  final nonce = base64Url.encode(List.generate(16, (_) => random.nextInt(256)));
  // An escaped "<" cannot close the script element, whatever the key holds.
  final key = jsonEncode(siteKey).replaceAll('<', r'\u003c');
  return '''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; base-uri 'none'; form-action 'none'; script-src 'nonce-$nonce' https://challenges.cloudflare.com; connect-src https://challenges.cloudflare.com; frame-src https://challenges.cloudflare.com; style-src 'unsafe-inline'">
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>html, body { margin: 0; padding: 0; background: transparent; } #widget { width: 100%; }</style>
</head>
<body>
<div id="widget"></div>
<script nonce="$nonce">
var widget;
function send(message) {
  $turnstileChannel.postMessage(JSON.stringify(message));
}
function resetCheck() {
  if (widget !== undefined) turnstile.reset(widget);
}
function renderCheck() {
  widget = turnstile.render('#widget', {
    sitekey: $key,
    language: 'en',
    size: 'flexible',
    // Nothing is solved again unless the app asks for it, so an unused page stays quiet.
    retry: 'never',
    'refresh-expired': 'never',
    'refresh-timeout': 'never',
    callback: function (token) { send({ event: 'token', token: token }); },
    'expired-callback': function () { send({ event: 'expired' }); },
    'timeout-callback': function () { send({ event: 'timeout' }); },
    'error-callback': function (code) {
      send({ event: 'error', code: String(code) });
      return true;
    },
    'before-interactive-callback': function () { send({ event: 'before-interactive' }); },
    'after-interactive-callback': function () { send({ event: 'after-interactive' }); }
  });
}
var script = document.createElement('script');
script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
script.nonce = '$nonce';
script.onload = renderCheck;
script.onerror = function () { send({ event: 'error', code: 'script' }); };
document.head.appendChild(script);
</script>
</body>
</html>
''';
}
