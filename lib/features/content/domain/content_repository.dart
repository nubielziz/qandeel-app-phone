import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/content/domain/help_article.dart';
import 'package:imei_hub/features/content/domain/site_page.dart';

/// The shop's written content: its pages and its help centre. All of it is public.
abstract interface class ContentRepository {
  /// Every published content page, newest first. Legal documents are not in the list; they are read by their slug.
  CachedResource<List<SitePageLink>> pages();

  /// One content page or legal document. When the slug holds nothing, its copy is removed and [onGone] is called.
  CachedResource<SitePage> page(String slug, {required void Function() onGone});

  /// The published help articles, in the staff's order.
  CachedResource<List<HelpArticle>> articles();

  /// The articles that match [text]. Neither the text nor the answer is kept on disk.
  Future<List<HelpArticle>> search(String text, {RequestCancellation? cancellation});

  /// One help article; [onGone] is as for [page].
  CachedResource<HelpArticle> article(String slug, {required void Function() onGone});

  /// Says whether an article helped. The API answers a repeated vote like a counted one.
  Future<void> vote(String slug, {required bool helpful});
}
