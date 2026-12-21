import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/content/data/help_article_dto.dart';
import 'package:imei_hub/features/content/data/site_page_dto.dart';

import '../support/contract.dart';

void main() {
  checkContract(
    'GET',
    '/store/v1/pages',
    (json) => [for (final row in listOf(SitePageLinkDto.fromJson)(json)) row.toDomain()],
    // For search engines; and the website shows when a page was updated, never when it was first published.
    ignored: {'seoDescription', 'noindex', 'publishedAt'},
  );
  checkContract(
    'GET',
    '/store/v1/pages/{slug}',
    (json) => object(SitePageDto.fromJson)(json).toDomain(),
    ignored: {
      // For search engines.
      'seoTitle', 'seoDescription', 'canonicalUrl', 'noindex',
      // The website shows the update date or the date a legal version came into force, never this one.
      'publishedAt',
      // `legal` alone says that a page is a legal document, and the slug says which one it is.
      'kind', 'legal.type',
      // For the record of a consent, which belongs to the checkout and not to reading the page.
      'legal.id', 'legal.requiresReacceptance',
    },
  );
  // The website shows no vote counts, and the API already sends the articles in the order of `sort`.
  const unread = {'helpfulYes', 'helpfulNo', 'sort'};
  checkContract(
    'GET',
    '/store/v1/help',
    (json) => [for (final row in listOf(HelpArticleDto.fromJson)(json)) row.toDomain()],
    ignored: unread,
  );
  checkContract(
    'GET',
    '/store/v1/help/{slug}',
    (json) => object(HelpArticleDto.fromJson)(json).toDomain(),
    ignored: unread,
  );
}
