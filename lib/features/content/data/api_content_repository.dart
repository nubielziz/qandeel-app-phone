import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/features/content/data/help_article_dto.dart';
import 'package:imei_hub/features/content/data/site_page_dto.dart';
import 'package:imei_hub/features/content/domain/content_repository.dart';
import 'package:imei_hub/features/content/domain/help_article.dart';
import 'package:imei_hub/features/content/domain/site_page.dart';

final class ApiContentRepository implements ContentRepository {
  const ApiContentRepository(this._api, this._store, this._now);

  /// The most pages one request may ask for.
  static const _pageRows = 100;

  /// The help centre is read in one request, so its categories and the chosen one are applied to every row of it.
  static const _helpRows = 1000;

  final ApiClient _api;
  final JsonStore _store;
  final DateTime Function() _now;

  @override
  CachedResource<List<SitePageLink>> pages() => CachedResource(
    store: _store,
    key: 'content.pages',
    load: _allPages,
    decode: (json) => [for (final row in listOf(SitePageLinkDto.fromJson)(json)) row.toDomain()],
    now: _now,
  );

  Future<List<Object?>> _allPages() async {
    final rows = <Object?>[];
    for (var start = 0; ; start += _pageRows) {
      final page = await _api.list(
        '/store/v1/pages',
        query: listQuery(start: start, limit: _pageRows),
        decodeItem: (json) => json,
      );
      rows.addAll(page.items);
      if (page.items.isEmpty || start + _pageRows >= page.total) return rows;
    }
  }

  @override
  CachedResource<SitePage> page(String slug, {required void Function() onGone}) => _bySlug(
    path: '/store/v1/pages/${segment(slug)}',
    key: 'content.page.$slug',
    decode: (json) => object(SitePageDto.fromJson)(json).toDomain(),
    onGone: onGone,
  );

  @override
  CachedResource<List<HelpArticle>> articles() => CachedResource(
    store: _store,
    key: 'content.help',
    load: () => _api.get(
      '/store/v1/help',
      query: listQuery(start: 0, limit: _helpRows),
      decode: (json) => json,
    ),
    decode: (json) => [for (final row in listOf(HelpArticleDto.fromJson)(json)) row.toDomain()],
    now: _now,
  );

  @override
  Future<List<HelpArticle>> search(String text, {RequestCancellation? cancellation}) async {
    final page = await _api.list(
      '/store/v1/help',
      query: listQuery(start: 0, limit: _helpRows, search: text),
      decodeItem: (json) => object(HelpArticleDto.fromJson)(json).toDomain(),
      cancellation: cancellation,
    );
    return page.items;
  }

  @override
  CachedResource<HelpArticle> article(String slug, {required void Function() onGone}) => _bySlug(
    path: '/store/v1/help/${segment(slug)}',
    key: 'content.help.$slug',
    decode: (json) => object(HelpArticleDto.fromJson)(json).toDomain(),
    onGone: onGone,
  );

  @override
  Future<void> vote(String slug, {required bool helpful}) =>
      _api.run(WriteMethod.post, '/store/v1/help/${segment(slug)}/vote', body: {'helpful': helpful});

  CachedResource<T> _bySlug<T>({
    required String path,
    required String key,
    required Decode<T> decode,
    required void Function() onGone,
  }) => CachedResource(
    store: _store,
    key: key,
    load: () async {
      try {
        return await _api.get(path, decode: (json) => json);
      } on ApiFailure catch (failure) {
        if (failure.code == ApiCodes.notFound) {
          await _store.delete(key);
          onGone();
        }
        rethrow;
      }
    },
    decode: decode,
    now: _now,
  );
}
