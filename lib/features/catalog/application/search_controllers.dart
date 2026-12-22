import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/recent_searches.dart';
import 'package:imei_hub/features/catalog/domain/search_options.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/search_text.dart';
import 'package:imei_hub/features/catalog/domain/suggestions.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// The searches made on this device. They stay after a sign-out.
final class RecentSearchesController extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() => ref.watch(catalogRepositoryProvider).recentSearches();

  /// Keeps a search that was made; an IMEI, a phone number, an address or a link is never kept.
  Future<void> add(String text) async {
    await future;
    // The list as it is now: another search may have been added while this one waited.
    await _keep(withRecentSearch(state.requireValue, text));
  }

  Future<void> clear() async {
    await future;
    await _keep(const []);
  }

  Future<void> _keep(List<String> searches) async {
    state = AsyncData(searches);
    await ref.read(catalogRepositoryProvider).saveRecentSearches(searches);
  }
}

final recentSearchesProvider = AsyncNotifierProvider<RecentSearchesController, List<String>>(
  RecentSearchesController.new,
);

/// The last 30 answers of the engine, by currency and text, so that typing back asks nothing.
final class _Answers {
  final _kept = <(String, String), SuggestAnswer>{};

  SuggestAnswer? read((String, String) key) {
    final answer = _kept.remove(key);
    if (answer != null) _kept[key] = answer;
    return answer;
  }

  void keep((String, String) key, SuggestAnswer answer) {
    _kept
      ..remove(key)
      ..[key] = answer;
    if (_kept.length > 30) _kept.remove(_kept.keys.first);
  }
}

final _answersProvider = Provider<_Answers>((ref) => _Answers());

/// The search box: its text, and the newest answer with the text it was asked for.
typedef Suggestions = ({String value, String answerFor, SuggestAnswer? answer});

/// Asks for suggestions while the person types.
final class SuggestionsController extends Notifier<Suggestions> {
  static const _delay = Duration(milliseconds: 150);

  Timer? _timer;
  RequestCancellation? _request;
  int _failures = 0;

  @override
  Suggestions build() {
    // The currency is ready by the time the first request leaves.
    ref.listen(currencyProvider, (_, _) {});
    ref.onDispose(_stop);
    _failures = 0;
    return (value: '', answerFor: '', answer: null);
  }

  /// The box is opened with [text] in it: asks at once, also after failures.
  void open(String text) {
    _failures = 0;
    _suggest(text, Duration.zero);
  }

  /// The text changed. The request before is cancelled; the next one leaves 150 ms after the last change, and at once for
  /// an empty box, which asks for the popular searches.
  void type(String text) => _suggest(text, suggestKey(text).isEmpty ? Duration.zero : _delay);

  /// A search was made or an option chosen: keeps [text] as a recent search and asks nothing more for it.
  Future<void> submit(String text) {
    _stop();
    return ref.read(recentSearchesProvider.notifier).add(text);
  }

  void _stop() {
    _timer?.cancel();
    _request?.cancel();
  }

  void _suggest(String text, Duration wait) {
    _stop();
    final currency = ref.read(currencyProvider).value?.code;
    final known = currency == null ? null : ref.read(_answersProvider).read((currency, suggestKey(text)));
    if (known != null) {
      state = (value: text, answerFor: text, answer: known);
      return;
    }
    state = (value: text, answerFor: state.answerFor, answer: state.answer);
    // Two failures in a row: nothing is asked until the box is opened again.
    if (_failures >= 2) return;
    if (wait == Duration.zero) {
      unawaited(_send(text));
    } else {
      _timer = Timer(wait, () => unawaited(_send(text)));
    }
  }

  Future<void> _send(String text) async {
    final ref = this.ref;
    final request = _request = RequestCancellation();
    String? currency;
    try {
      currency = (await ref.read(currencyProvider.future)).code;
    } on Failure {
      // The API then prices in its base currency.
    }
    if (request.isCancelled) return;
    try {
      final answer = await ref
          .read(catalogRepositoryProvider)
          .suggest(typedQuery(text), currency: currency, cancellation: request);
      if (request.isCancelled) return;
      _failures = 0;
      // An answer of the fallback is shown but not kept, so the box recovers with the engine.
      if (currency != null && answer.engine != SearchEngine.fallback) {
        ref.read(_answersProvider).keep((currency, suggestKey(text)), answer);
      }
      state = (value: state.value, answerFor: text, answer: answer);
    } on CancelledFailure {
      return;
    } on Failure {
      if (!request.isCancelled) _failures++;
    }
  }
}

final suggestionsProvider = NotifierProvider.autoDispose<SuggestionsController, Suggestions>(SuggestionsController.new);

/// What the search box offers under its text.
final searchOptionsProvider = Provider.autoDispose<SearchOptions>((ref) {
  final box = ref.watch(suggestionsProvider);
  return searchOptions(
    value: box.value,
    answer: box.answer,
    answerFor: box.answerFor,
    recent: ref.watch(recentSearchesProvider).value ?? const [],
  );
});

/// The popular searches for a search that found nothing. A read that fails gives none.
final popularSearchesProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  try {
    final answer = await ref.watch(catalogRepositoryProvider).suggest('');
    return answer.popular.take(8).toList();
  } on Failure {
    return const [];
  }
});
