import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/home.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';
import 'package:json_annotation/json_annotation.dart';

part 'home_dto.g.dart';

/// Reads [rows] one by one: a row of another shape costs only itself. [fromJson] is of a `checked` DTO.
List<T> _each<T>(Object? rows, T Function(Json row) fromJson) => [
  if (rows is List<dynamic>)
    for (final row in rows) ?_one(row, fromJson),
];

T? _one<T>(Object? row, T Function(Json row) fromJson) {
  if (row is! Json) return null;
  try {
    return fromJson(row);
  } on CheckedFromJsonException {
    return null;
  } on FormatException {
    return null;
  }
}

/// The cards of a section that can be drawn: a card without a link or a title is not one.
List<Service> _cards(Object? rows) => _each(
  rows,
  (row) => HomeCardDto.fromJson(row).card.toDomain(),
).where((card) => card.slug.trim().isNotEmpty && card.title.trim().isNotEmpty).toList();

List<HomePicture> _pictures(Object? rows, AppLinks links) => [
  for (final picture in _each(rows, HomeImageDto.fromJson)) ?picture.toDomain(links),
];

/// `GET /store/v1/home-banners`.
@JsonSerializable(createToJson: false)
final class HomeBannersDto {
  const HomeBannersDto({required this.banners});

  factory HomeBannersDto.fromJson(Json json) => _$HomeBannersDtoFromJson(json);

  final List<dynamic> banners;

  List<HomePicture> toDomain(AppLinks links) => _pictures(banners, links).take(12).toList();
}

@JsonSerializable(createToJson: false, checked: true)
final class HomeImageDto {
  const HomeImageDto({
    required this.id,
    required this.title,
    required this.linkUrl,
    required this.imageUrl,
    required this.width,
    required this.height,
  });

  factory HomeImageDto.fromJson(Json json) => _$HomeImageDtoFromJson(json);

  final int id;
  final String title;

  /// Read loosely: a link that cannot be used does not cost the picture.
  final Object? linkUrl;
  final String imageUrl;
  final int width;
  final int height;

  /// Null without a title, a picture of the API or a size.
  HomePicture? toDomain(AppLinks links) {
    final path = mediaPath(imageUrl);
    if (path == null || title.trim().isEmpty || width <= 0 || height <= 0) return null;
    return HomePicture(
      id: id,
      title: title,
      picturePath: path,
      width: width,
      height: height,
      destination: switch (linkUrl) {
        final String link => links.fromStaffLink(link),
        _ => null,
      },
    );
  }
}

/// `GET /store/v1/home-sections`.
@JsonSerializable(createToJson: false)
final class HomeSectionsDto {
  const HomeSectionsDto({required this.sections});

  factory HomeSectionsDto.fromJson(Json json) => _$HomeSectionsDtoFromJson(json);

  final List<dynamic> sections;

  List<HomeSection> toDomain(AppLinks links) =>
      arrangeHomeSections([for (final section in _each(sections, HomeSectionDto.fromJson)) ?section.toDomain(links)]);
}

/// One section. The decorations are read each on its own: a value that does not fit is as if it were not set.
@JsonSerializable(createToJson: false, checked: true)
final class HomeSectionDto {
  const HomeSectionDto({
    required this.id,
    required this.title,
    required this.kind,
    required this.source,
    required this.category,
    required this.subtitle,
    required this.label,
    required this.rowCount,
    required this.cardSize,
    required this.style,
    required this.services,
    required this.images,
    required this.voiceSearch,
  });

  factory HomeSectionDto.fromJson(Json json) => _$HomeSectionDtoFromJson(json);

  final int id;
  final String title;
  final String kind;
  final Object? source;
  final Object? category;
  final Object? subtitle;
  final Object? label;
  final Object? rowCount;
  final Object? cardSize;
  final Object? style;
  final Object? services;
  final Object? images;
  final Object? voiceSearch;

  /// Null for a section that cannot be drawn.
  HomeSection? toDomain(AppLinks links) {
    if (title.trim().isEmpty) return null;
    final note = subtitle;
    final line = note is String && note.trim().isNotEmpty ? note.trim() : null;
    final tag = _one(label, HomeLabelDto.fromJson);
    final shownLabel = tag == null ? null : ShopLabel.of(tag.text, tag.color);
    final highlighted = style == 'highlight';
    final cards = _cards(services);
    final pictures = _pictures(images, links);
    final voice = _one(voiceSearch, VoiceSearchDto.fromJson)?.toDomain();
    final from = source;
    final group = _one(category, HomeCategoryDto.fromJson)?.slug;
    final rows = rowCount;
    return switch (kind) {
      'services' when cards.isNotEmpty => HomeSection.services(
        id: id,
        title: title,
        subtitle: line,
        label: shownLabel,
        highlighted: highlighted,
        services: cards,
        rows: rows is int && rows >= 1 ? rows : 1,
        cardSize: cardSize == 'compact' ? HomeCardSize.compact : HomeCardSize.full,
        viewAll: viewAllOf(source: from is String ? from : null, categorySlug: group),
      ),
      'images' when pictures.isNotEmpty => HomeSection.images(
        id: id,
        title: title,
        subtitle: line,
        label: shownLabel,
        highlighted: highlighted,
        images: pictures,
      ),
      'voice_search_bot' when voice != null => HomeSection.voiceSearch(id: id, title: title, voice: voice),
      _ => null,
    };
  }
}

@JsonSerializable(createToJson: false, checked: true)
final class HomeCategoryDto {
  const HomeCategoryDto({required this.slug});

  factory HomeCategoryDto.fromJson(Json json) => _$HomeCategoryDtoFromJson(json);

  final String slug;
}

@JsonSerializable(createToJson: false, checked: true)
final class HomeLabelDto {
  const HomeLabelDto({required this.text, required this.color});

  factory HomeLabelDto.fromJson(Json json) => _$HomeLabelDtoFromJson(json);

  final String text;
  final String color;
}

/// A service card inside a section: the card of every list, read so that its failure stays its own.
@JsonSerializable(createToJson: false, checked: true)
final class HomeCardDto {
  const HomeCardDto({required this.card});

  factory HomeCardDto.fromJson(Json json) => _$HomeCardDtoFromJson(json);

  @JsonKey(readValue: sameObject)
  final ServiceDto card;
}

@JsonSerializable(createToJson: false, checked: true)
final class VoiceSearchDto {
  const VoiceSearchDto({
    required this.eyebrow,
    required this.body,
    required this.cta,
    required this.steps,
    required this.bot,
    required this.greeting,
    required this.examples,
  });

  factory VoiceSearchDto.fromJson(Json json) => _$VoiceSearchDtoFromJson(json);

  final String eyebrow;
  final String body;
  final String cta;
  final List<VoiceStepDto> steps;
  final VoiceBotDto bot;
  final String greeting;
  final List<dynamic> examples;

  /// Null without a link that opens the bot: the section's one action would lead nowhere.
  VoiceSearch? toDomain() {
    final shown = [for (final example in _each(examples, VoiceExampleDto.fromJson)) ?example.toDomain()];
    final address = botAddress(bot.url);
    if (address == null) return null;
    return VoiceSearch(
      eyebrow: eyebrow,
      body: body,
      cta: cta,
      steps: [for (final step in steps) (title: step.title, body: step.body)],
      bot: (name: bot.name, handle: bot.handle, address: address),
      greeting: greeting,
      examples: shown.take(3).toList(),
    );
  }
}

@JsonSerializable(createToJson: false)
final class VoiceStepDto {
  const VoiceStepDto({required this.title, required this.body});

  factory VoiceStepDto.fromJson(Json json) => _$VoiceStepDtoFromJson(json);

  final String title;
  final String body;
}

@JsonSerializable(createToJson: false)
final class VoiceBotDto {
  const VoiceBotDto({required this.name, required this.handle, required this.url});

  factory VoiceBotDto.fromJson(Json json) => _$VoiceBotDtoFromJson(json);

  final String name;
  final String handle;
  final String url;
}

@JsonSerializable(createToJson: false, checked: true)
final class VoiceExampleDto {
  const VoiceExampleDto({
    required this.transcript,
    required this.phrases,
    required this.understood,
    required this.results,
  });

  factory VoiceExampleDto.fromJson(Json json) => _$VoiceExampleDtoFromJson(json);

  final String transcript;
  final List<VoicePhraseDto> phrases;
  final String understood;
  final List<dynamic> results;

  VoiceExample? toDomain() => voiceExample(
    transcript: transcript,
    phrases: [for (final phrase in phrases) (spoken: phrase.spoken, term: phrase.term, label: phrase.label)],
    understood: understood,
    results: _cards(results),
  );
}

@JsonSerializable(createToJson: false)
final class VoicePhraseDto {
  const VoicePhraseDto({required this.spoken, required this.term, required this.label});

  factory VoicePhraseDto.fromJson(Json json) => _$VoicePhraseDtoFromJson(json);

  final String spoken;
  final String term;
  final String label;
}
