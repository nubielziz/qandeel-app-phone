import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/catalog/application/search_controllers.dart';

/// Says that a search found nothing, and offers the popular ones instead.
class SearchNothing extends ConsumerWidget {
  const SearchNothing({required this.onSearch, super.key});

  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final popular = ref.watch(popularSearchesProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppPage.side, 26, AppPage.side, 6),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SearchHeading('No services match'),
                const SizedBox(height: 6),
                Text(
                  popular?.isEmpty ?? false
                      ? 'Check the spelling or try fewer words.'
                      : 'Check the spelling, try fewer words, or start from a popular search.',
                  style: AppType.body.copyWith(color: context.colors.inkSoft),
                ),
              ],
            ),
          ),
        ),
        if (popular != null && popular.isNotEmpty)
          RiseIn(rises: false, child: PopularSearches(popular, onSearch: onSearch)),
      ],
    );
  }
}

class PopularSearches extends StatelessWidget {
  const PopularSearches(this.phrases, {required this.onSearch, super.key});

  final List<String> phrases;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(AppPage.side, 20, AppPage.side, 10),
        child: SearchHeading('Popular searches'),
      ),
      SearchChips([for (final phrase in phrases) (label: phrase, onTap: () => onSearch(phrase))]),
    ],
  );
}

/// The title of a part of the search.
class SearchHeading extends StatelessWidget {
  const SearchHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Heading(Text(text, style: AppType.subheading));
}

/// Short offers beside each other.
class SearchChips extends StatelessWidget {
  const SearchChips(this.chips, {super.key});

  final List<({String label, VoidCallback onTap})> chips;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (:label, :onTap) in chips)
          Pressable(
            onTap: onTap,
            radius: BorderRadius.circular(24),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: context.colors.sunken, borderRadius: BorderRadius.circular(24)),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(label, style: AppType.segment.copyWith(fontWeight: FontWeight.w600)),
              ),
            ),
          ),
      ],
    ),
  );
}

/// "Did you mean …?" with the corrected words in bold.
Widget correctionText(String correction) => Text.rich(
  TextSpan(
    children: [
      const TextSpan(text: 'Did you mean '),
      TextSpan(
        text: correction,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      const TextSpan(text: '?'),
    ],
  ),
);
