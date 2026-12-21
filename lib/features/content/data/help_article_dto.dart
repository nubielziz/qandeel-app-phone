import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/content/domain/help_article.dart';
import 'package:json_annotation/json_annotation.dart';

part 'help_article_dto.g.dart';

/// A row of `GET /store/v1/help`, and `GET /store/v1/help/{slug}`.
@JsonSerializable(createToJson: false)
final class HelpArticleDto {
  const HelpArticleDto({
    required this.id,
    required this.slug,
    required this.category,
    required this.question,
    required this.answerMd,
    required this.updatedAt,
  });

  factory HelpArticleDto.fromJson(Json json) => _$HelpArticleDtoFromJson(json);

  final int id;
  final String slug;
  final String category;
  final String question;
  final String answerMd;
  final String updatedAt;

  HelpArticle toDomain() => HelpArticle(
    id: id,
    slug: slug,
    category: category,
    question: question,
    answer: answerMd,
    updatedAt: parseTime(updatedAt),
  );
}
