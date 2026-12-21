import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

part 'home.freezed.dart';

/// A picture of the home page: a banner of the slider or one of a section.
@freezed
abstract class HomePicture with _$HomePicture {
  const factory HomePicture({
    required int id,

    /// Read out in place of the picture.
    required String title,

    /// A media path, for `mediaAddress`.
    required String picturePath,
    required int width,
    required int height,

    /// Where a tap leads, or null for a picture without a usable link.
    required AppDestination? destination,
  }) = _HomePicture;
}

enum HomeCardSize { full, compact }

/// A section of the home page that the staff arrange.
@freezed
sealed class HomeSection with _$HomeSection {
  /// A row of service cards, or a grid of [rows] where there is room.
  const factory HomeSection.services({
    required int id,
    required String title,
    required String? subtitle,
    required ShopLabel? label,
    required bool highlighted,
    required List<Service> services,
    required int rows,
    required HomeCardSize cardSize,

    /// The list that shows the same services, or null when there is none.
    required ServicesDestination? viewAll,
  }) = ServicesSection;

  const factory HomeSection.images({
    required int id,
    required String title,
    required String? subtitle,
    required ShopLabel? label,
    required bool highlighted,
    required List<HomePicture> images,
  }) = ImagesSection;

  /// How the Telegram bot finds a service from a voice note.
  const factory HomeSection.voiceSearch({required int id, required String title, required VoiceSearch voice}) =
      VoiceSearchSection;
}

typedef VoiceStep = ({String title, String body});
typedef VoiceBot = ({String name, String handle, Uri address});

/// Words of an example's sentence, what the bot read them as, and a short name for them.
typedef VoicePhrase = ({String spoken, String term, String label});

@freezed
abstract class VoiceSearch with _$VoiceSearch {
  const factory VoiceSearch({
    required String eyebrow,
    required String body,

    /// The words of the link that opens the bot.
    required String cta,
    required List<VoiceStep> steps,
    required VoiceBot bot,
    required String greeting,
    required List<VoiceExample> examples,
  }) = _VoiceSearch;
}

/// A sentence a customer says and what the bot makes of it.
@freezed
abstract class VoiceExample with _$VoiceExample {
  const factory VoiceExample({
    required String transcript,
    required List<VoicePhrase> phrases,
    required String understood,
    required List<Service> results,
  }) = _VoiceExample;
}

/// An example with enough to show (a sentence, a phrase, what was understood and a card), cut to what fits, else null.
VoiceExample? voiceExample({
  required String transcript,
  required Iterable<VoicePhrase> phrases,
  required String understood,
  required Iterable<Service> results,
}) {
  final sentence = transcript.replaceAll(RegExp(r'\s+'), ' ').trim();
  final kept = [
    for (final phrase in phrases)
      if (phrase.spoken.trim().isNotEmpty && phrase.term.trim().isNotEmpty)
        (spoken: phrase.spoken.trim(), term: phrase.term.trim(), label: phrase.label.trim()),
  ].take(3).toList();
  final cards = results.take(3).toList();
  if (sentence.isEmpty || understood.trim().isEmpty || kept.isEmpty || cards.isEmpty) return null;
  return VoiceExample(transcript: sentence, phrases: kept, understood: understood.trim(), results: cards);
}

/// The link to the Telegram bot, or null for anything that is not `https://t.me/…`.
Uri? botAddress(String link) {
  if (RegExp(r'[\s\x00-\x1f\x7f-\x9f\\]').hasMatch(link)) return null;
  final address = Uri.tryParse(link);
  final isBot =
      address != null &&
      address.isScheme('https') &&
      address.host == 't.me' &&
      address.userInfo.isEmpty &&
      address.port == 443;
  return isBot ? address : null;
}

/// The label staff gave a section: 1 to 16 characters on a `#rrggbb` colour, else none.
ShopLabel? homeLabel(String text, String color) {
  final word = text.trim();
  if (word.isEmpty || word.runes.length > 16 || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)) return null;
  return ShopLabel(text: word, color: color.toLowerCase());
}

/// Where "view all" of a services section leads: its one category, else the list in the order the section is made of.
ServicesDestination? viewAllOf({required String? source, required String? categorySlug}) {
  if (categorySlug != null && categorySlug.trim().isNotEmpty) return ServicesDestination(categories: [categorySlug]);
  return switch (source) {
    'popular' || 'newest' => ServicesDestination(sort: source),
    'featured' => const ServicesDestination(),
    _ => null,
  };
}

/// The sections as the page shows them: the voice search section first and only one of it, then the others in the API's
/// order, at most 12 in all.
List<HomeSection> arrangeHomeSections(Iterable<HomeSection> sections) {
  var hasVoice = false;
  final kept = [
    for (final section in sections)
      if (section is! VoiceSearchSection || !hasVoice && (hasVoice = true)) section,
  ].take(12).toList();
  return [...kept.whereType<VoiceSearchSection>(), ...kept.where((section) => section is! VoiceSearchSection)];
}
