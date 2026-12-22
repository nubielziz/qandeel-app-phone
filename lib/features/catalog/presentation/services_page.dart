import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/application/search_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/category_groups.dart';
import 'package:imei_hub/features/catalog/domain/chosen_categories.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/catalog/presentation/categories_sheet.dart';
import 'package:imei_hub/features/catalog/presentation/price_list_page.dart';
import 'package:imei_hub/features/catalog/presentation/services_filter_sheet.dart';
import 'package:imei_hub/features/catalog/presentation/services_filters.dart';
import 'package:imei_hub/features/catalog/presentation/services_parts.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_menu.dart';
import 'package:material_ui/material_ui.dart';

/// The services of the shop with their types, categories, filters and prices.
///
/// It is the body of the Services tab. With a [start] that is opened over the tabs it is a page of its own.
class ServicesPage extends ConsumerStatefulWidget {
  const ServicesPage({super.key, this.start});

  /// The list a link, "View all" or a category asks for. Another one replaces what the page shows.
  final ServicesDestination? start;

  @override
  ConsumerState<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends ConsumerState<ServicesPage> {
  final _scroll = ScrollController();

  /// The list the person made out of the one the page opened with.
  CatalogQuery? _chosen;

  /// The list whose services are still on screen although reading it again did not reach the shop.
  CatalogQuery? _outOfReach;

  /// When the services on screen were read, and of which list they are.
  ({CatalogQuery list, DateTime time})? _read;

  /// The same service can stand in the tab and in a page over it, and only one of its pictures flies.
  late final String _place = 'services ${identityHashCode(this)}';

  @override
  void didUpdateWidget(ServicesPage old) {
    super.didUpdateWidget(old);
    if (old.start == widget.start) return;
    _chosen = null;
    _toTop();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toTop() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  void _show(CatalogQuery query) {
    setState(() => _chosen = query);
    _toTop();
  }

  /// The tab opens with the services people buy most.
  static CatalogQuery _tabList(List<ServiceType> types) =>
      CatalogQuery(types: types.take(1), sort: ServiceSort.popular);

  /// What [query] is without its filters. The text searched for stays, and so does a type that the buttons show.
  static CatalogQuery _plainOf(CatalogQuery query, CatalogQuery opened, {required bool ownList}) => CatalogQuery(
    search: query.search,
    types: opened.types.length != 1
        ? const []
        : query.types.length == 1
        ? query.types
        : opened.types,
    sort: ownList ? opened.sort : null,
  );

  /// The services for a phone, when its number is what was searched for.
  static CatalogQuery _forImei(CatalogQuery query) => query.changed(
    search: '',
    types: const [ServiceType.imei],
    sort: query.sort == ServiceSort.relevance ? ServiceSort.popular : query.sort,
  );

  /// Reads the list and the categories again, also after neither could be read at first.
  Future<void> _refresh(CatalogQuery shown) async {
    final hasServices = ref.read(catalogListProvider(shown)).hasValue;
    final wasOutOfReach = _outOfReach == shown;
    unawaited(ref.read(catalogCategoriesProvider.notifier).refresh());
    unawaited(ref.read(ownPricesProvider.notifier).refresh());
    await refreshOrTell(context, () async {
      final failure = await ref.read(catalogListProvider(shown).notifier).refresh();
      if (!mounted) return null;
      if (failure is! NetworkFailure || !hasServices || wasOutOfReach) return failure;
      // The banner over the services says it the first time.
      setState(() => _outOfReach = shown);
      return null;
    });
  }

  /// Keeps [_outOfReach] and [_read] true, whoever had the list read: a pull, another currency, the end of the list.
  void _follow(CatalogQuery shown) => ref.listen(catalogListProvider(shown), (before, now) {
    final (old, list) = (before?.value, now.value);
    // Only an answer of the shop brings other rows.
    if (list == null || identical(old?.items, list.items)) return;
    _outOfReach = null;
    // The next page leaves the rows before it as old as they are.
    if (!(old?.isLoadingMore ?? false)) _read = (list: shown, time: ref.read(clockProvider)());
  });

  /// "Prices from 5:45:12 PM UTC", with the day when it was another one.
  String? _ageOf(CatalogQuery shown) {
    final read = _read;
    if (read == null || read.list != shown) return null;
    final today = formatDate(read.time) == formatDate(ref.read(clockProvider)());
    return 'Prices from ${today ? clockTimeUtc(read.time) : formatDateTime(read.time)}';
  }

  /// The list for an IMEI takes only categories of its own kind; a search counts what it found in all of them.
  Future<void> _changeCategory(CatalogQuery query, CatalogQuery shown) async {
    final forImei = shown != query;
    final choice = await showCategoriesSheet(context, shown, types: forImei ? shown.types : const []);
    if (choice == null || !mounted) return;
    final category = choice.category;
    _show(
      category == null
          ? query.changed(categories: const [])
          : query.changed(
              categories: [(id: category.id, name: category.name)],
              // The list for an IMEI has its type already.
              types: forImei ? null : [category.type],
            ),
    );
  }

  Future<void> _filter(CatalogQuery query, CatalogQuery plain) async {
    final wanted = await showServicesFilterSheet(context, query: query, plain: plain);
    if (wanted != null && wanted != query && mounted) _show(wanted);
  }

  void _openPriceList() =>
      unawaited(Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const PriceListPage())));

  @override
  Widget build(BuildContext context) {
    final types = ref.watch(shopConfigProvider).value?.serviceTypes ?? defaultServiceTypes;
    final start = widget.start;
    final opened = start == null ? AsyncData(_tabList(types)) : ref.watch(linkedQueryProvider(start));
    final isTab = start == null || context.findAncestorStateOfType<ShellState>() != null;
    final isMerchant = ref.watch(accountScopeOrNullProvider)?.isMerchant ?? false;
    final priceList = isMerchant
        ? AppIconButton(LucideIcons.listOrdered, label: 'Price list', onTap: _openPriceList)
        : null;
    final body = _body(context, opened, types, end: isTab ? AppNavigationBar.roomOf(context) : _pageEnd(context));
    if (!isTab) {
      return AppPage(
        bar: TopBar('Services', spokenTitle: _spokenTitle(_chosen ?? opened.value), actions: [?priceList]),
        child: body,
      );
    }
    return Column(
      children: [
        TabHeader(
          'Services',
          end: Row(mainAxisSize: MainAxisSize.min, children: [?priceList, const AccountBell()]),
        ),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: true, child: body),
        ),
      ],
    );
  }

  /// The tab with all services has the same title, and the page can open over it.
  static String _spokenTitle(CatalogQuery? query) => switch (query) {
    CatalogQuery(categories: [final category]) => 'Services, ${category.name}',
    CatalogQuery(types: [final type]) => 'Services, ${nameOfType(type)}',
    _ => 'Selected services',
  };

  static double _pageEnd(BuildContext context) => MediaQuery.viewPaddingOf(context).bottom + AppPage.side;

  Widget _body(BuildContext context, AsyncValue<CatalogQuery> opened, List<ServiceType> types, {required double end}) {
    final query = _chosen ?? opened.value;
    if (query == null) return _opening(opened, end: end);
    // Both are of the text searched for; the services for an IMEI are a list of their own.
    ref.watch(catalogListProvider(query));
    final info = query.isSearch ? ref.watch(catalogSearchInfoProvider(query)) : null;
    final shown = info?.imei == null ? query : _forImei(query);
    _follow(shown);
    final list = ref.watch(catalogListProvider(shown));
    final controller = ref.read(catalogListProvider(shown).notifier);
    final plain = _plainOf(query, opened.value ?? query, ownList: widget.start == null);
    final filters = activeFilters(query, plain: plain, currency: ref.watch(currencyProvider).value?.code);
    // Also while the banner hides their card: let go and started again, they would be read twice.
    final categories = ref.watch(categoriesChosenFirstProvider);
    final offline = _outOfReach == shown && list.hasValue;

    return PullToRefresh(
      onRefresh: () => _refresh(shown),
      child: LoadsMore(
        onMore: controller.loadMore,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 0),
              sliver: SliverList.list(
                children: [
                  if (offline)
                    OfflineBanner(note: _ageOf(shown), onRetry: () => _refresh(shown))
                  else
                    ServicesSearchBox(
                      text: query.search,
                      filters: filters.length,
                      onSearch: () => Go.of(context).search(text: query.search),
                      onClear: () => _show(query.changed(search: '')),
                      onFilter: () => unawaited(_filter(query, plain)),
                    ),
                  if (info?.imei != null)
                    const Padding(padding: EdgeInsets.only(top: 12), child: ImeiNote())
                  else if (types.length > 1)
                    Padding(padding: const EdgeInsets.only(top: 12), child: _typeButtons(types, query)),
                  if (!offline) _categories(categories, query, shown),
                  if (filters.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: ActiveFilterChips(filters, onChanged: _show, onClear: () => _show(plain)),
                    ),
                  if (query.isSearch && info != null && info.imei == null) _SearchNotes(query, info, onSearch: _show),
                  if (list.value case final list? when !list.isEmpty && (query.isSearch || filters.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          serviceCountText(list.total),
                          style: AppType.small.copyWith(color: context.colors.inkFaint),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (list.value case final list? when !list.isEmpty)
              Arrivals(
                key: ValueKey(shown),
                count: list.items.length,
                child: _services(context, list.items, shown, info?.imei, offline: offline),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppPage.side, 12, AppPage.side, 0),
                sliver: SliverToBoxAdapter(
                  child: Loaded(
                    list,
                    waiting: const ServicesBones(),
                    onRetry: () => _refresh(shown),
                    builder: (_) =>
                        _Nothing(query: shown, plain: plain, filtered: filters.isNotEmpty, onChanged: _show),
                  ),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(AppPage.side, 0, AppPage.side, end),
              sliver: SliverToBoxAdapter(
                child: switch (list.value) {
                  final list? => ListEnd(list, onMore: controller.loadMore),
                  null => const SizedBox.shrink(),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A link that names a category waits for the categories.
  Widget _opening(AsyncValue<CatalogQuery> opened, {required double end}) => ListView(
    padding: EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, end),
    children: [
      Loaded(
        opened,
        waiting: const ServicesBones(),
        onRetry: () => refreshOrTell(context, ref.read(catalogCategoriesProvider.notifier).refresh),
        builder: (_) => const SizedBox.shrink(),
      ),
    ],
  );

  Widget _typeButtons(List<ServiceType> types, CatalogQuery query) => ConnectedButtons<ServiceType?>(
    label: 'Service type',
    choices: [
      for (final type in types) Choice(type, nameOfType(type), icon: types.length > 4 ? null : iconOfType(type)),
    ],
    value: query.types.length == 1 ? query.types.single : null,
    onChanged: (type) => _show(query.changed(types: [?type], categories: const [])),
  );

  Widget _categories(AsyncValue<List<CategoryEntry>> all, CatalogQuery query, CatalogQuery shown) {
    final entries = all.value
        ?.where((entry) => shown.types.isEmpty || shown.types.contains(entry.category.type))
        .toList();
    // Without them the list goes on: what is wrong with the shop is told there.
    final hidden = entries == null ? all.hasError : entries.isEmpty;
    if (hidden) return const SizedBox.shrink();
    final chosen = {for (final category in query.categories) ?category.id};
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: CategoryCard(
        entries: entries,
        type: shown.types.length == 1 ? shown.types.single : null,
        chosen: [
          for (final entry in entries ?? const <CategoryEntry>[])
            if (chosen.contains(entry.category.id)) entry,
        ],
        onTap: () => unawaited(_changeCategory(query, shown)),
      ),
    );
  }

  Widget _services(
    BuildContext context,
    List<Service> services,
    CatalogQuery shown,
    String? imei, {
    required bool offline,
  }) {
    final columns = ServiceRow.columnsOf(context);
    final rows = <Widget Function()>[];
    var index = 0;
    void add(List<Service> some) {
      for (var from = 0; from < some.length; from += columns) {
        final first = index;
        final row = some.skip(from).take(columns).toList();
        index += row.length;
        rows.add(
          () => Padding(
            padding: const EdgeInsets.only(bottom: ServiceRow.gap),
            child: ServiceRow([
              for (final (place, service) in row.indexed)
                Arrival(
                  key: ValueKey(service.id),
                  index: first + place,
                  child: ServiceTile(service, place: _place, imei: imei, outOfReach: offline),
                ),
            ]),
          ),
        );
      }
    }

    // Only that order brings a category in one piece.
    if (shown.sort == ServiceSort.group) {
      for (final (:category, :services) in groupByCategory(services)) {
        final first = index;
        rows.add(() => Arrival(index: first, child: SectionTitle(category.name)));
        add(services);
      }
    } else {
      add(services);
    }
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(AppPage.side, shown.sort == ServiceSort.group ? 6 : 12, AppPage.side, 0),
      sliver: SliverList.builder(itemCount: rows.length, itemBuilder: (_, index) => rows[index]()),
    );
  }
}

/// What a search says besides its services: a better spelling, and how exact it is.
class _SearchNotes extends StatelessWidget {
  const _SearchNotes(this.query, this.info, {required this.onSearch});

  final CatalogQuery query;
  final SearchInfo info;
  final ValueChanged<CatalogQuery> onSearch;

  @override
  Widget build(BuildContext context) {
    final byPrice = query.sort == ServiceSort.priceAsc || query.sort == ServiceSort.priceDesc;
    final notes = [
      if (info.engine == SearchEngine.fallback) 'Simple search is in use right now.',
      if (info.truncated) '${byPrice ? 'Sorted' : 'Filtered'} by price among the best 1000 matches.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (info.didYouMean case final better?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: LinkButton('Did you mean $better?', onTap: () => onSearch(query.changed(search: better))),
          ),
        for (final note in notes)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(note, style: AppType.small.copyWith(color: context.colors.inkFaint)),
          ),
      ],
    );
  }
}

/// The list of [query] without a service: why, and the way to one that has some.
class _Nothing extends ConsumerWidget {
  const _Nothing({required this.query, required this.plain, required this.filtered, required this.onChanged});

  final CatalogQuery query;
  final CatalogQuery plain;
  final bool filtered;
  final ValueChanged<CatalogQuery> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final popular = query.isSearch ? ref.watch(popularSearchesProvider).value ?? const <String>[] : const <String>[];
    final clear = filtered ? AppButton('Clear filters', kind: ButtonKind.stage, onTap: () => onChanged(plain)) : null;
    if (!query.isSearch) {
      return filtered
          ? StageMessage(
              icon: LucideIcons.searchX,
              title: 'No services match your filters',
              text: 'Try a different search or remove some filters.',
              actions: [?clear],
            )
          : const StageMessage(
              icon: LucideIcons.packageOpen,
              title: 'No services are listed yet',
              text: 'New services will appear here soon.',
            );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StageMessage(
          icon: LucideIcons.searchX,
          title: 'No services match “${query.search}”',
          text: popular.isEmpty
              ? 'Check the spelling or try fewer words.'
              : 'Check the spelling, try fewer words, or start from a popular search.',
          actions: [?clear],
        ),
        if (popular.isNotEmpty) ...[
          const SizedBox(height: 14),
          const SectionTitle('Popular searches'),
          Wrap(
            spacing: 8,
            runSpacing: context.largeText ? 8 : 0,
            children: [
              for (final text in popular) PillButton(text, onTap: () => onChanged(query.changed(search: text))),
            ],
          ),
        ],
      ],
    );
  }
}
