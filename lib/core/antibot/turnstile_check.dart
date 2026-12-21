import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:imei_hub/core/antibot/human_check.dart';
import 'package:imei_hub/core/antibot/turnstile_bridge.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Where the anti-bot check stands. In [needsPerson] the widget waits for a tap, so a screen has to show it.
enum TurnstileState { idle, solving, needsPerson, solved, failed }

/// The real [HumanCheck]: Cloudflare's Turnstile widget on a page in a WebView.
final class TurnstileCheck implements HumanCheck {
  TurnstileCheck({required this._bridge, required this._now});

  /// How long a call waits for a token.
  static const timeout = Duration(seconds: 10);

  /// How long a call waits while the widget needs a tap: the person has to notice the box first.
  static const interactionTimeout = Duration(minutes: 2);

  /// Cloudflare accepts a token for five minutes. The last half minute is left for the request to reach the server.
  static const tokenLifetime = Duration(minutes: 4, seconds: 30);

  final TurnstileBridge _bridge;
  final DateTime Function() _now;

  final _state = ValueNotifier(TurnstileState.idle);
  final List<_Call> _calls = [];
  ({String value, DateTime receivedAt})? _ready;

  /// False until a page is loaded, and again when it failed or is gone.
  bool _loaded = false;

  /// The widget's token expired unused: it asks for no other one by itself.
  bool _expired = false;
  bool _needsTap = false;

  /// Time-outs in a row without a word from the page. One may be a slow network; after two the page counts as dead.
  int _silentTimeouts = 0;
  bool _disposed = false;

  ValueListenable<TurnstileState> get state => _state;

  /// The WebView to show on the protected forms. Read it again when [state] changes: a view that could not be set up
  /// is replaced.
  WebViewController get controller => _bridge.controller;

  /// Gets a token under way ahead of [token]: a screen calls it when it opens a protected form.
  void prepare() {
    if (_disposed) return;
    final ready = _ready;
    if (ready == null) {
      _wake();
    } else if (!_isFresh(ready.receivedAt)) {
      _ready = null;
      _renew();
    }
  }

  @override
  Future<String> token() {
    if (_disposed) return Future.error(const HumanCheckFailure(reason: 'disposed'));
    if (_ready case final ready?) {
      _ready = null;
      _renew();
      if (_isFresh(ready.receivedAt)) return Future.value(ready.value);
    } else {
      _wake();
    }
    final call = _Call();
    _calls.add(call);
    _startClock(call);
    return call.answer.future;
  }

  /// Fails the waiting calls and stops the page.
  void dispose() {
    _disposed = true;
    _ready = null;
    _refuseAll('disposed');
    _state.dispose();
    _bridge.dispose();
  }

  bool _isFresh(DateTime receivedAt) => _now().difference(receivedAt) < tokenLifetime;

  /// Makes sure a token is on its way, on the page that is there when it can still bring one.
  void _wake() {
    if (!_loaded || _silentTimeouts >= 2) {
      _load();
    } else if (_expired) {
      _renew();
    } else {
      _state.value = _needsTap ? TurnstileState.needsPerson : TurnstileState.solving;
    }
  }

  void _load() {
    _loaded = true;
    _expired = false;
    _needsTap = false;
    _silentTimeouts = 0;
    _state.value = TurnstileState.solving;
    unawaited(_bridge.load(onMessage: _receive, onGone: _lose).catchError((Object _) => _fail('load')));
  }

  /// Asks for the next token: of the widget on the page, or of a new page when there is none.
  void _renew() {
    if (!_loaded) return _load();
    _expired = false;
    _needsTap = false;
    _state.value = TurnstileState.solving;
    unawaited(_bridge.reset().catchError((Object _) => _replacePage()));
  }

  /// The system ended the page. A waiting call lives through this once, so a page that keeps being ended cannot hold it
  /// for ever.
  void _lose() {
    if (_calls.any((call) => call.lostPage)) return _fail('page-gone');
    for (final call in _calls) {
      call.lostPage = true;
    }
    _replacePage();
  }

  /// The page cannot be used any more: waiting calls get a new one at once, else the next use loads it.
  void _replacePage() {
    if (_disposed) return;
    _loaded = false;
    if (_calls.isNotEmpty) {
      _load();
      _calls.forEach(_startClock);
    } else if (_ready == null) {
      _state.value = TurnstileState.idle;
    }
  }

  void _receive(String message) {
    if (_disposed) return;
    final Object? event;
    try {
      event = jsonDecode(message);
    } on FormatException {
      return;
    }
    switch (event) {
      case {'event': 'token', 'token': final String token} when token.isNotEmpty:
        _silentTimeouts = 0;
        _accept(token);
      case {'event': 'expired'} when _ready != null:
        _ready = null;
        _expired = true;
        _state.value = TurnstileState.idle;
      case {'event': 'before-interactive'}:
        _silentTimeouts = 0;
        _interaction(needsTap: true);
      case {'event': 'after-interactive'} when _needsTap:
        _silentTimeouts = 0;
        _interaction(needsTap: false);
      case {'event': 'timeout'}:
        _fail('interaction-timeout');
      case {'event': 'error', 'code': final String code}:
        _fail(code);
    }
  }

  /// Hands a token to the oldest waiting call only, or keeps it for the next one.
  void _accept(String token) {
    _needsTap = false;
    if (_calls.isEmpty) {
      _ready = (value: token, receivedAt: _now());
      _state.value = TurnstileState.solved;
      return;
    }
    _calls.removeAt(0).give(token);
    _renew();
    _calls.forEach(_startClock);
  }

  void _interaction({required bool needsTap}) {
    _needsTap = needsTap;
    _state.value = needsTap ? TurnstileState.needsPerson : TurnstileState.solving;
    _calls.forEach(_startClock);
  }

  void _startClock(_Call call) {
    call.clock?.cancel();
    final patience = _needsTap ? interactionTimeout : timeout;
    call.clock = Timer(patience, () => _giveUp(call));
  }

  void _giveUp(_Call call) {
    _calls.remove(call);
    call.refuse('timeout');
    if (_calls.isEmpty) {
      // The page goes on: the next call waits on it, and a late token is still taken.
      _silentTimeouts++;
      _state.value = TurnstileState.failed;
    }
  }

  void _fail(String reason) {
    if (_disposed) return;
    _ready = null;
    _loaded = false;
    // Refused first: whoever hears of the failure may call again at once.
    _refuseAll(reason);
    _state.value = TurnstileState.failed;
  }

  void _refuseAll(String reason) {
    for (final call in _calls) {
      call.refuse(reason);
    }
    _calls.clear();
  }
}

/// One `token()` call that waits.
final class _Call {
  final answer = Completer<String>();
  Timer? clock;
  bool lostPage = false;

  void give(String token) {
    clock?.cancel();
    answer.complete(token);
  }

  void refuse(String reason) {
    clock?.cancel();
    answer.completeError(HumanCheckFailure(reason: reason));
  }
}
