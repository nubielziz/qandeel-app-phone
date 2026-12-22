import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/content/data/api_content_repository.dart';
import 'package:imei_hub/features/content/domain/content_repository.dart';
import 'package:imei_hub/features/content/domain/help_article.dart';
import 'package:imei_hub/features/content/domain/site_page.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:meta/meta.dart';

final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => ApiContentRepository(ref.watch(apiClientProvider), ref.watch(jsonStoreProvider), ref.watch(clockProvider)),
);

/// The published content pages.
final class SitePagesController extends CachedNotifier<List<SitePageLink>> {
  @override
  CachedResource<List<SitePageLink>> resource() => ref.watch(contentRepositoryProvider).pages();
}

final sitePagesProvider = AsyncNotifierProvider.autoDispose<SitePagesController, List<SitePageLink>>(
  SitePagesController.new,
);

/// One public answer read by its slug. A slug that holds nothing is the value null ("does not exist"), not an error.
abstract class _SlugNotifier<T> extends CachedNotifier<T?> {
  _SlugNotifier(this.slug);

  final String slug;

  CachedResource<T> read(ContentRepository repository, void Function() onGone);

  @override
  CachedResource<T?> resource() => read(ref.watch(contentRepositoryProvider), () {
    if (ref.mounted) state = AsyncData<T?>(null);
  });

  @override
  Future<T?> build() async {
    try {
      return await super.build();
    } on ApiFailure catch (failure) {
      if (failure.code != ApiCodes.notFound) rethrow;
      return null;
    }
  }

  /// A slug that holds nothing is not a failure here either: the value already says it.
  @override
  Future<Failure?> refresh() async {
    final failure = await super.refresh();
    return failure is ApiFailure && failure.code == ApiCodes.notFound ? null : failure;
  }
}

/// One content page or legal document.
final class SitePageController extends _SlugNotifier<SitePage> {
  SitePageController(super.slug);

  @override
  CachedResource<SitePage> read(ContentRepository repository, void Function() onGone) =>
      repository.page(slug, onGone: onGone);
}

final sitePageProvider = AsyncNotifierProvider.autoDispose.family<SitePageController, SitePage?, String>(
  SitePageController.new,
);

/// Whether the shop shows its help centre. Settings that cannot be read count as on, as on the website.
final helpCenterOnProvider = FutureProvider<bool>((ref) async {
  try {
    return await ref.watch(shopConfigProvider.selectAsync((config) => config.helpCenter));
  } on ProviderException {
    return true;
  }
});

/// What a screen of the help centre has: [HelpOn] with its content, or [HelpOff] while the shop keeps the help centre off.
@immutable
sealed class Help<T> {
  const Help();
}

final class HelpOff<T> extends Help<T> {
  const HelpOff();
}

final class HelpOn<T> extends Help<T> {
  const HelpOn(this.value);

  final T value;
}

/// The front of the help centre.
@immutable
final class HelpCenter {
  const HelpCenter({required this.all, required this.articles});

  /// Every article: the categories come from these, and none at all means nothing was written yet.
  final List<HelpArticle> all;

  /// The articles the chosen category and the search leave.
  final List<HelpArticle> articles;

  List<String> get categories => helpCategories(all);
}

/// The chosen category (null for all) and the search text (empty for none).
typedef HelpFilter = ({String? category, String search});

/// What the person picked and typed in the help centre.
final class HelpFilterController extends Notifier<HelpFilter> {
  @override
  HelpFilter build() => (category: null, search: '');

  void choose(String? category) => state = (category: category, search: state.search);

  void search(String typed) => state = (category: state.category, search: helpSearchText(typed));
}

final helpFilterProvider = NotifierProvider.autoDispose<HelpFilterController, HelpFilter>(HelpFilterController.new);

final class _HelpArticlesController extends CachedNotifier<List<HelpArticle>> {
  @override
  CachedResource<List<HelpArticle>> resource() => ref.watch(contentRepositoryProvider).articles();
}

final _helpArticlesProvider = AsyncNotifierProvider.autoDispose<_HelpArticlesController, List<HelpArticle>>(
  _HelpArticlesController.new,
);

/// The articles the help centre shows for [helpFilterProvider]. A new search cancels the one before.
final class HelpCenterController extends AsyncNotifier<Help<HelpCenter>> {
  @override
  Future<Help<HelpCenter>> build() async {
    final filter = ref.watch(helpFilterProvider);
    final repository = ref.watch(contentRepositoryProvider);
    final cancellation = RequestCancellation();
    ref.onDispose(cancellation.cancel);
    final on = await ref.watch(helpCenterOnProvider.future);
    // A newer filter took over while the settings were read.
    if (cancellation.isCancelled) throw const CancelledFailure();
    if (!on) return const HelpOff();
    final all = await ref.watch(_helpArticlesProvider.future);
    final found = filter.search.isEmpty ? all : await repository.search(filter.search, cancellation: cancellation);
    return HelpOn(HelpCenter(all: all, articles: articlesIn(filter.category, found)));
  }

  /// Reads the articles again, and the search when there is one, until the new rows are shown; what is on screen stays.
  /// Returns why it failed, or null.
  Future<Failure?> refresh() async {
    final on = await ref.read(helpCenterOnProvider.future);
    // The screen can be closed while the settings are read.
    if (!on || !ref.mounted) return null;
    final failure = await ref.read(_helpArticlesProvider.notifier).refresh();
    if (failure != null || !ref.mounted) return failure;
    try {
      // The rows follow the list just read, so with a search text they are asked for once more.
      await future;
      return null;
    } on Failure catch (searchFailure) {
      // Cancelled means the screen was closed meanwhile.
      return searchFailure is CancelledFailure ? null : searchFailure;
    }
  }
}

final helpCenterProvider = AsyncNotifierProvider.autoDispose<HelpCenterController, Help<HelpCenter>>(
  HelpCenterController.new,
);

final class _HelpArticleCopyController extends _SlugNotifier<HelpArticle> {
  _HelpArticleCopyController(super.slug);

  @override
  CachedResource<HelpArticle> read(ContentRepository repository, void Function() onGone) =>
      repository.article(slug, onGone: onGone);
}

final _helpArticleCopyProvider = AsyncNotifierProvider.autoDispose
    .family<_HelpArticleCopyController, HelpArticle?, String>(_HelpArticleCopyController.new);

/// One help article by its slug; null when there is no such article.
final class HelpArticleController extends AsyncNotifier<Help<HelpArticle?>> {
  HelpArticleController(this.slug);

  final String slug;

  @override
  Future<Help<HelpArticle?>> build() async {
    final on = await ref.watch(helpCenterOnProvider.future);
    // The screen was closed while the settings were read.
    if (!ref.mounted) throw const CancelledFailure();
    if (!on) return const HelpOff();
    return HelpOn(await ref.watch(_helpArticleCopyProvider(slug).future));
  }

  /// Reads the article again; what is on screen stays. Returns why it failed, or null.
  Future<Failure?> refresh() async {
    final on = await ref.read(helpCenterOnProvider.future);
    // The screen can be closed while the settings are read.
    if (!on || !ref.mounted) return null;
    return ref.read(_helpArticleCopyProvider(slug).notifier).refresh();
  }
}

final helpArticleProvider = AsyncNotifierProvider.autoDispose.family<HelpArticleController, Help<HelpArticle?>, String>(
  HelpArticleController.new,
);

/// The "was this helpful?" vote on one article, kept while the app runs: an accepted vote is not sent again.
final class HelpVoteController extends ActionNotifier<void> {
  Future<void> vote(String slug, {required bool helpful}) async {
    if (state is ActionDone<void> || !await ref.read(helpCenterOnProvider.future)) return;
    await perform(() => ref.read(contentRepositoryProvider).vote(slug, helpful: helpful));
  }

  @override
  void reset() {
    if (state is! ActionDone<void>) super.reset();
  }
}

/// The vote of the article with this id (the words of its slug can change, the id cannot).
final helpVoteProvider = NotifierProvider.family<HelpVoteController, ActionState<void>, int>(
  (_) => HelpVoteController(),
);
