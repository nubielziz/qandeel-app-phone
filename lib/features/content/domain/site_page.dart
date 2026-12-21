import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';

part 'site_page.freezed.dart';

/// The kinds of content pages in the list of pages.
enum SitePageKind implements WireEnum {
  page('static'),
  blog('blog'),
  unknown('');

  const SitePageKind(this.wire);

  @override
  final String wire;
}

/// A content page as the list of pages knows it.
@freezed
abstract class SitePageLink with _$SitePageLink {
  const factory SitePageLink({
    required SitePageKind kind,
    required String slug,
    required String title,
    required DateTime updatedAt,
  }) = _SitePageLink;
}

/// A content page or a legal document.
@freezed
abstract class SitePage with _$SitePage {
  const factory SitePage({
    required String slug,
    required String title,

    /// Markdown.
    required String body,
    required DateTime updatedAt,

    /// The version in force when the page is a legal document, else null.
    required LegalVersion? legal,
  }) = _SitePage;
}

/// The version of a legal document and the day it came into force.
@freezed
abstract class LegalVersion with _$LegalVersion {
  const factory LegalVersion({required String version, required DateTime effectiveFrom}) = _LegalVersion;
}
