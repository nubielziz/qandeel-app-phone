import 'package:freezed_annotation/freezed_annotation.dart';

part 'help_article.freezed.dart';

/// One question of the help centre with its answer.
@freezed
abstract class HelpArticle with _$HelpArticle {
  const factory HelpArticle({
    required int id,

    /// The id and the words of the question; the API reads only the id.
    required String slug,

    /// Empty when the article has none.
    required String category,
    required String question,

    /// Markdown.
    required String answer,
    required DateTime updatedAt,
  }) = _HelpArticle;
}

/// The categories of these articles, each once, in the order they come. The website offers them when there are two or more.
List<String> helpCategories(List<HelpArticle> articles) => List.unmodifiable({
  for (final article in articles)
    if (article.category.isNotEmpty) article.category,
});

/// The articles of [category], or all of them when it is null.
List<HelpArticle> articlesIn(String? category, List<HelpArticle> articles) => category == null
    ? articles
    : List.unmodifiable([
        for (final article in articles)
          if (article.category == category) article,
      ]);

/// What was typed in the search box, cut to what the API takes.
String helpSearchText(String typed) {
  final text = typed.trim();
  return text.length > 200 ? text.substring(0, 200) : text;
}
