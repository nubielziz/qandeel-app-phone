import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/application/search_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/catalog/domain/search_options.dart';
import 'package:imei_hub/features/catalog/domain/search_text.dart';
import 'package:imei_hub/features/catalog/domain/suggestions.dart';
import 'package:imei_hub/features/catalog/presentation/search_nothing.dart';

/// What lies under the field before a search: for an empty field the camera, the recent and the popular searches, else what the
/// typed text could mean.
class SearchOffers extends ConsumerWidget {
  const SearchOffers({required this.onSearch, required this.onFill, super.key});

  final ValueChanged<String> onSearch;

  /// Puts a phrase in the field without searching for it.
  final ValueChanged<String> onFill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typed = ref.watch(suggestionsProvider.select((box) => box.value));
    final options = ref.watch(searchOptionsProvider);
    return SingleChildScrollView(
      // The keyboard covers half of the offers.
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(top: 8, bottom: 24 + MediaQuery.paddingOf(context).bottom),
      child: typed.trim().isEmpty
          ? _Start(options, onSearch: onSearch, onFill: onFill)
          : switch (imeiFromQuery(typed)) {
              final imei? => _ImeiOffer(imei, onTap: () => onSearch(typed)),
              // Only signs: there is nothing to search for.
              null when !CatalogQuery(search: typed).isSearch => SearchNothing(onSearch: onSearch),
              null => _Suggestions(typed, options, onSearch: onSearch, onFill: onFill),
            },
    );
  }
}

class _Start extends ConsumerWidget {
  const _Start(this.options, {required this.onSearch, required this.onFill});

  final SearchOptions options;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onFill;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
        child: Pressable(
          onTap: Go.of(context).scan,
          child: Surface(
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Row(
                children: [
                  AppIcon(LucideIcons.scanLine, size: 22, color: context.colors.accentInk),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Scan an IMEI', style: AppType.bodyStrong)),
                ],
              ),
            ),
          ),
        ),
      ),
      if (options.recent.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(AppPage.side, 12, AppPage.side, 0),
          child: Row(
            children: [
              const Expanded(child: SearchHeading('Recent searches')),
              const SizedBox(width: 12),
              LinkButton('Clear', onTap: () => ref.read(recentSearchesProvider.notifier).clear()),
            ],
          ),
        ),
        for (final text in options.recent)
          _PhraseRow(
            text,
            icon: LucideIcons.history,
            onTap: () => onSearch(text),
            onFill: () => onFill('$text '),
            child: Text(text),
          ),
      ],
      if (options.popular.isNotEmpty) RiseIn(rises: false, child: PopularSearches(options.popular, onSearch: onSearch)),
    ],
  );
}

/// The API searches for no service with an IMEI, so it leads to the services that take one.
class _ImeiOffer extends StatelessWidget {
  const _ImeiOffer(this.imei, {required this.onTap});

  final String imei;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
    child: Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SearchHeading('This looks like an IMEI'),
                const SizedBox(height: 4),
                Text(imei, style: AppType.body.tabular.copyWith(color: context.colors.inkSoft)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppButton('Choose a service for it', small: true, onTap: onTap),
        ],
      ),
    ),
  );
}

class _Suggestions extends ConsumerWidget {
  const _Suggestions(this.typed, this.options, {required this.onSearch, required this.onFill});

  final String typed;
  final SearchOptions options;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onFill;

  /// Read out when an answer changes what is offered.
  String? get _count {
    final SearchOptions(:completions, :didYouMean, :services) = options;
    final phrases = completions.length + (didYouMean == null ? 0 : 1);
    if (phrases + services.length == 0) return null;
    return '$phrases ${phrases == 1 ? 'suggestion' : 'suggestions'}, '
        '${services.length} ${services.length == 1 ? 'service' : 'services'}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Choosing a service or a filter ends the search too, without leaving the words for the results.
    void leaveFor(AppDestination destination) {
      unawaited(ref.read(suggestionsProvider.notifier).submit(typed));
      Go.of(context).to(destination);
    }

    final SearchOptions(:completions, :didYouMean, :services, :filters) = options;
    final text = typed.trim();
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: _count,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PhraseRow(text, icon: LucideIcons.search, onTap: () => onSearch(typed), child: Text('Search for “$text”')),
          for (final phrase in completions)
            _PhraseRow(
              phrase,
              icon: LucideIcons.search,
              onTap: () => onSearch(phrase),
              onFill: () => onFill('$phrase '),
              child: _completion(phrase),
            ),
          if (didYouMean != null)
            _PhraseRow(
              didYouMean,
              icon: LucideIcons.circleQuestionMark,
              onTap: () => onSearch(didYouMean),
              onFill: () => onFill('$didYouMean '),
              child: correctionText(didYouMean),
            ),
          if (services.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(AppPage.side, 20, AppPage.side, 6),
              child: SearchHeading('Services'),
            ),
            for (final service in services)
              _ServiceOffer(service, onTap: () => leaveFor(AppDestination.service(service.slug))),
          ],
          if (filters.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(AppPage.side, 20, AppPage.side, 10),
              child: SearchHeading('Filters'),
            ),
            SearchChips([
              for (final filter in filters)
                (
                  label: '${_nameOf(filter)}${filter.count > 0 ? ' (${formatNumber(filter.count)})' : ''}',
                  onTap: () => leaveFor(_listOf(queryForFilter(typed, filter))),
                ),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _completion(String phrase) {
    final (typed: start, :rest) = completionParts(phrase, typed);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: start),
          TextSpan(text: rest, style: _strong),
        ],
      ),
    );
  }

  /// The page of the services shows its filters and can remove them.
  static AppDestination _listOf(CatalogQuery query) => AppDestination.services(
    search: query.isSearch ? query.search : null,
    brands: query.brands,
    networks: query.networks,
    countries: query.countries,
    // The address of a category: only its number counts, the words are for one that is not listed.
    categories: [for (final (:id, :name) in query.categories) '${id ?? ''}-$name'],
  );

  /// The label of a filter names its kind most of the time, as in "Brand: Samsung".
  static String _nameOf(SuggestFilter filter) {
    if (RegExp(r'^[^:]{1,20}:\s').hasMatch(filter.label)) return filter.label;
    return switch (filter.kind) {
      SuggestFilterKind.brand => 'Brand: ${filter.label}',
      SuggestFilterKind.network => 'Carrier: ${filter.label}',
      SuggestFilterKind.country => 'Country: ${filter.label}',
      SuggestFilterKind.category => 'Category: ${filter.label}',
      SuggestFilterKind.unknown => filter.label,
    };
  }
}

const _strong = TextStyle(fontWeight: FontWeight.w700);

/// A text to search for. The arrow at its end puts it in the field instead, to add another word.
class _PhraseRow extends StatelessWidget {
  const _PhraseRow(this.phrase, {required this.icon, required this.onTap, required this.child, this.onFill});

  final String phrase;
  final LucideIcon icon;
  final VoidCallback onTap;
  final VoidCallback? onFill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.inkFaint;
    return Row(
      children: [
        Expanded(
          child: Pressable(
            onTap: onTap,
            row: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.fromLTRB(AppPage.side, 6, onFill == null ? AppPage.side : 0, 6),
                child: Row(
                  children: [
                    AppIcon(icon, size: 19, color: ink),
                    const SizedBox(width: 12),
                    Expanded(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (onFill case final onFill?)
          Padding(
            padding: const EdgeInsets.only(right: 1),
            child: AppIconButton(
              LucideIcons.arrowUpLeft,
              label: 'Fill in $phrase',
              size: 18,
              color: ink,
              onTap: onFill,
            ),
          ),
      ],
    );
  }
}

/// A service that matches what is typed, at the price of whoever looks.
class _ServiceOffer extends ConsumerWidget {
  const _ServiceOffer(this.service, {required this.onTap});

  static const _picture = 44.0;

  final SuggestedService service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final SuggestedService(:brand, :availability) = service;
    final art = ServiceArt(
      type: service.type,
      picturePath: service.picturePath,
      brand: brand,
      network: service.network,
      title: service.title,
    );
    final picture = art.picture(width: _picture);
    final price = switch (ref.watch(ownPriceProvider(service.id))) {
      PublicPrice() => _price(moneyText(ref, service.gross)),
      OwnPrice(:final price) => _price(moneyText(ref, price)),
      PendingPrice() => const Bone(width: 48, height: 14),
      UnavailablePrice() => Text('Not available', style: AppType.small.copyWith(color: colors.inkFaint)),
      FailedPrice() => const SizedBox.shrink(),
    };
    final large = context.largeText;
    return Pressable(
      onTap: onTap,
      row: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppPage.side, vertical: 8),
        child: Row(
          crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            Surface(
              radius: 12,
              clips: true,
              // The logos are drawn for a light ground.
              color: art.fills ? null : colors.plate,
              child: SizedBox.square(
                dimension: _picture,
                child: art.fills ? picture : Padding(padding: const EdgeInsets.all(8), child: picture),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        for (final (:text, :marked) in service.titleParts)
                          TextSpan(text: text, style: marked ? _strong : null),
                      ],
                    ),
                    maxLines: large ? null : 2,
                    overflow: large ? null : TextOverflow.ellipsis,
                    style: AppType.body,
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        if (brand.isNotEmpty) TextSpan(text: brand),
                        if (brand.isNotEmpty && availability != ServiceAvailability.unknown)
                          const TextSpan(text: ' · '),
                        switch (availability) {
                          ServiceAvailability.inStock => TextSpan(
                            text: 'In stock',
                            style: TextStyle(color: colors.success),
                          ),
                          ServiceAvailability.onRequest => const TextSpan(text: 'On request'),
                          ServiceAvailability.unknown => const TextSpan(),
                        },
                      ],
                    ),
                    style: AppType.small.copyWith(color: colors.inkFaint),
                  ),
                  if (large) price,
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: 12), price],
          ],
        ),
      ),
    );
  }

  static Widget _price(String text) => Text(text, style: AppType.bodyStrong.tabular);
}
