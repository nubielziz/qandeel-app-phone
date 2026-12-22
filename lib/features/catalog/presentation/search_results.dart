import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/imei_boxes.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart' show SearchEngine, SearchInfo;
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/presentation/search_nothing.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// The services a search found. An IMEI is no search: it leads to the services that take one, and goes along with each of them.
class SearchResults extends ConsumerWidget {
  const SearchResults(this.query, {required this.onSearch, super.key});

  final CatalogQuery query;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final found = ref.watch(catalogListProvider(query));
    final info = ref.watch(catalogSearchInfoProvider(query));
    final imei = info?.imei;
    final shown = imei != null && (found.value?.isEmpty ?? false) ? CatalogQuery(types: [ServiceType.imei]) : query;
    final list = catalogListProvider(shown);
    final head = _Head(info, onSearch: onSearch);
    return Loaded(
      ref.watch(list),
      onRetry: () => ref.invalidate(list),
      waiting: _Page(
        slivers: [
          SliverToBoxAdapter(child: head),
          const SliverToBoxAdapter(child: _Waiting()),
        ],
      ),
      failure: (failure) => _Page(
        slivers: [
          SliverToBoxAdapter(child: head),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
            sliver: SliverToBoxAdapter(child: FailureMessage(failure, onRetry: () => ref.invalidate(list))),
          ),
        ],
      ),
      builder: (services) {
        void more() => ref.read(list.notifier).loadMore();
        return PullToRefresh(
          onRefresh: () => refreshOrTell(context, ref.read(list.notifier).refresh),
          child: LoadsMore(
            onMore: more,
            child: Arrivals(
              key: ValueKey(shown),
              count: services.items.length,
              child: _Page(
                found: services.isEmpty ? null : services.total,
                slivers: [
                  SliverToBoxAdapter(child: head),
                  if (services.isEmpty)
                    SliverToBoxAdapter(child: imei == null ? SearchNothing(onSearch: onSearch) : const _NoImeiService())
                  else
                    _Grid(
                      services.items,
                      imei: imei,
                      // The database, which answers when the search engine is down, does not know which one fits best.
                      best:
                          imei == null && shown.sort == ServiceSort.relevance && info?.engine != SearchEngine.fallback,
                    ),
                  SliverToBoxAdapter(child: ListEnd(services, onMore: more)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The scroll view of every state, so that a pull and large text always have room.
class _Page extends StatelessWidget {
  const _Page({required this.slivers, this.found});

  final List<Widget> slivers;

  /// How many services there are, for a screen reader: it does not see them come.
  final int? found;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    physics: const AlwaysScrollableScrollPhysics(),
    slivers: [
      SliverToBoxAdapter(
        child: Semantics(
          container: found != null,
          liveRegion: found != null,
          label: switch (found) {
            null => null,
            1 => '1 service',
            final found => '${formatNumber(found)} services',
          },
          child: const SizedBox(height: 8),
        ),
      ),
      ...slivers,
      SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
    ],
  );
}

/// What the search found out besides its services.
class _Head extends StatelessWidget {
  const _Head(this.info, {required this.onSearch});

  /// Null until the search answered.
  final SearchInfo? info;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    final info = this.info;
    if (info == null) return const SizedBox.shrink();
    final SearchInfo(:imei, :didYouMean) = info;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (imei != null) ...[
            Surface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [const SearchHeading('Services for this IMEI'), const SizedBox(height: 12), ImeiBoxes(imei)],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (didYouMean != null)
            Pressable(
              onTap: () => onSearch(didYouMean),
              radius: BorderRadius.circular(12),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.centerLeft,
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: context.colors.accentInk),
                  child: correctionText(didYouMean),
                ),
              ),
            ),
          if (info.truncated) const _Note('Showing the best matches'),
          if (info.engine == SearchEngine.fallback) const _Note('Simple search is in use right now'),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.inkFaint;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          AppIcon(LucideIcons.info, size: 15, color: ink),
          const SizedBox(width: 7),
          Expanded(
            child: Text(text, style: AppType.small.copyWith(color: ink)),
          ),
        ],
      ),
    );
  }
}

/// The services in rows of cards.
class _Grid extends StatelessWidget {
  const _Grid(this.services, {required this.imei, required this.best});

  final List<Service> services;
  final String? imei;

  /// Whether the first one is the best match.
  final bool best;

  @override
  Widget build(BuildContext context) {
    final columns = ServiceRow.columnsOf(context);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
      sliver: SliverList.separated(
        itemCount: (services.length / columns).ceil(),
        separatorBuilder: (_, _) => const SizedBox(height: ServiceRow.gap),
        itemBuilder: (context, row) => ServiceRow([
          for (var i = row * columns; i < (row + 1) * columns && i < services.length; i++)
            Arrival(key: ValueKey(services[i].id), index: i, child: _tile(i)),
        ]),
      ),
    );
  }

  Widget _tile(int index) {
    final tile = ServiceTile(services[index], place: 'search', imei: imei);
    if (index > 0 || !best) return tile;
    return MergeSemantics(
      child: Stack(
        children: [
          tile,
          const Positioned(left: 8, top: 8, child: IgnorePointer(child: _BestMatch())),
        ],
      ),
    );
  }
}

class _BestMatch extends StatelessWidget {
  const _BestMatch();

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: context.colors.primary, borderRadius: BorderRadius.circular(12)),
    child: Text(
      'Best match',
      style: AppType.captionStrong.copyWith(color: AppColors.onPrimary, fontWeight: FontWeight.w700),
    ),
  );
}

/// The shop sells no service that takes an IMEI at the moment.
class _NoImeiService extends StatelessWidget {
  const _NoImeiService();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppPage.side, vertical: 6),
    child: Text(
      'The shop has no service for an IMEI right now.',
      style: AppType.body.copyWith(color: context.colors.inkSoft),
    ),
  );
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
    child: Breathing(
      label: 'Searching',
      child: Column(
        spacing: ServiceRow.gap,
        children: [
          for (var row = 0; row < 3; row++)
            ServiceRow([for (var i = 0; i < ServiceRow.columnsOf(context); i++) const ServiceCardBones()]),
        ],
      ),
    ),
  );
}
