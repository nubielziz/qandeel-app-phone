import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/application/merchant_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_price_query.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/presentation/categories_sheet.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_menu.dart';

/// Every service at the price a merchant account pays, to read through or to take along as a file.
class PriceListPage extends ConsumerWidget {
  const PriceListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountScopeOrNullProvider);
    if (account?.isMerchant ?? false) return const _PriceList();
    return AppPage(
      bar: const TopBar('Price list'),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, MediaQuery.viewPaddingOf(context).bottom + 16),
        child: StageMessage(
          icon: LucideIcons.lock,
          title: 'For merchants',
          text: 'The price list shows the prices of a merchant account.',
          actions: [
            if (account == null)
              AppButton(
                'Sign in',
                kind: ButtonKind.stage,
                onTap: () => Go.of(context).to(const AppDestination.signIn()),
              ),
            AppButton(
              'Become a merchant',
              kind: account == null ? ButtonKind.stageQuiet : ButtonKind.stage,
              onTap: () => Go.of(context).to(const AppDestination.becomeMerchant()),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceList extends ConsumerStatefulWidget {
  const _PriceList();

  @override
  ConsumerState<_PriceList> createState() => _PriceListState();
}

class _PriceListState extends ConsumerState<_PriceList> {
  final _typed = TextEditingController();
  Timer? _pause;

  String _search = '';
  ServiceType? _type;
  CatalogCategory? _category;
  PriceListSort _sort = PriceListSort.category;

  /// Holds the categories from the first look at them until the list is pulled: they take a read of all its rows.
  ProviderSubscription<Object>? _categories;

  MerchantPriceQuery get _query =>
      MerchantPriceQuery(search: _search, type: _type, categoryId: _category?.id, sort: _sort);

  bool get _filtered => _search.trim().isNotEmpty || _type != null || _category != null;

  @override
  void dispose() {
    _pause?.cancel();
    _typed.dispose();
    super.dispose();
  }

  void _find(String text) {
    _pause?.cancel();
    // Cleared at once: nobody waits to see the whole list again.
    if (text.isEmpty) {
      setState(() => _search = '');
    } else {
      _pause = Timer(SearchBox.typingPause, () => setState(() => _search = text));
    }
  }

  void _clear() {
    _pause?.cancel();
    _typed.clear();
    setState(() {
      _search = '';
      _type = null;
      _category = null;
    });
  }

  Future<void> _chooseSort() async {
    final sort = await showChoiceSheet(
      context,
      title: 'Sort by',
      choices: const [
        (value: PriceListSort.category, label: 'Category'),
        (value: PriceListSort.name, label: 'Name (A to Z)'),
        (value: PriceListSort.type, label: 'Type'),
      ],
      chosen: _sort,
    );
    if (sort != null && mounted) setState(() => _sort = sort);
  }

  Future<void> _chooseType() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final types = ref.read(shopConfigProvider).value?.serviceTypes ?? defaultServiceTypes;
    final type = await showChoiceSheet(
      context,
      title: 'Type',
      choices: [
        // The unknown type stands for all of them.
        (value: ServiceType.unknown, label: 'All'),
        for (final type in types) (value: type, label: nameOfType(type)),
      ],
      chosen: _type ?? ServiceType.unknown,
    );
    if (type == null || !mounted) return;
    setState(() {
      _type = type == ServiceType.unknown ? null : type;
      if (_type != null && _category?.type != _type) _category = null;
    });
  }

  Future<void> _chooseCategory() async {
    FocusManager.instance.primaryFocus?.unfocus();
    _categories ??= ref.listenManual(merchantCategoriesProvider, (_, _) {});
    final choice = await showCategoriesSheet(
      context,
      CatalogQuery(categories: [if (_category case final category?) (id: category.id, name: category.name)]),
      priceList: true,
    );
    if (choice == null || !mounted) return;
    setState(() {
      _category = choice.category;
      // A category of another type would leave nothing to show.
      if (_type != null && _category != null) _type = _category!.type;
    });
  }

  Future<void> _refresh(MerchantPriceListController list) {
    _categories?.close();
    _categories = null;
    return refreshOrTell(context, list.refresh);
  }

  Future<void> _export() => downloadAndSave(
    context,
    ref,
    download: () => ref.read(priceExportProvider.notifier).export(_query),
    failure: () => ref.read(priceExportProvider).failure,
  );

  @override
  Widget build(BuildContext context) {
    final query = _query;
    final list = ref.watch(merchantPriceListProvider(query));
    final controller = ref.read(merchantPriceListProvider(query).notifier);
    return AppPage(
      bar: TopBar(
        'Price list',
        actions: [AppIconButton(LucideIcons.arrowUpDown, label: 'Sort', onTap: () => unawaited(_chooseSort()))],
      ),
      bottom: Consumer(builder: (context, ref, _) => _bottom(context, ref)),
      child: PullToRefresh(
        onRefresh: () => _refresh(controller),
        child: LoadsMore(
          onMore: controller.loadMore,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 4),
                sliver: SliverList.list(
                  children: [
                    SearchBox(controller: _typed, hint: 'Find a service', onChanged: _find),
                    const SizedBox(height: 14),
                    _fields(context),
                  ],
                ),
              ),
              if (list.value case final list? when !list.isEmpty)
                Arrivals(key: ValueKey(query), count: list.items.length, child: _rows(list.items))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppPage.side, 12, AppPage.side, 0),
                  sliver: SliverToBoxAdapter(
                    child: Loaded(
                      list,
                      waiting: const Breathing(label: 'Loading the prices', child: _Bones()),
                      onRetry: () => refreshOrTell(context, controller.refresh),
                      builder: (_) => _nothing(),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(AppPage.side, 0, AppPage.side, 16),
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
      ),
    );
  }

  /// Has a context of its own: the page itself would build all its rows again with every frame of the keyboard.
  Widget _bottom(BuildContext context, WidgetRef ref) {
    // With the keyboard open the rows need the room.
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return const SizedBox.shrink();
    return BottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_search.trim().isNotEmpty) ...[
            Text(
              'The file holds the chosen type and category, not only what the search finds.',
              style: AppType.small.copyWith(color: context.colors.inkSoft),
            ),
            const SizedBox(height: 10),
          ],
          AppButton(
            'Export CSV',
            icon: LucideIcons.fileDown,
            busy: ref.watch(priceExportProvider).isRunning,
            onTap: () => unawaited(_export()),
          ),
        ],
      ),
    );
  }

  Widget _fields(BuildContext context) {
    final type = _type;
    final fields = [
      ChoiceField(
        label: 'Type',
        hint: 'All',
        value: type == null ? null : nameOfType(type),
        onTap: () => unawaited(_chooseType()),
      ),
      ChoiceField(label: 'Category', hint: 'All', value: _category?.name, onTap: () => unawaited(_chooseCategory())),
    ];
    return context.largeText
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: fields)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [for (final field in fields) Expanded(child: field)],
          );
  }

  Widget _nothing() => _filtered
      ? StageMessage(
          icon: LucideIcons.searchX,
          title: 'No services match your filters',
          text: 'Try a different search or remove some filters.',
          actions: [AppButton('Clear filters', kind: ButtonKind.stage, onTap: _clear)],
        )
      : const StageMessage(
          icon: LucideIcons.packageOpen,
          title: 'No services are listed yet',
          text: 'New services will appear here soon.',
        );

  Widget _rows(List<MerchantService> services) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
    sliver: SliverList.builder(
      itemCount: services.length,
      itemBuilder: (context, index) {
        final service = services[index];
        final opensCategory =
            _sort == PriceListSort.category && (index == 0 || services[index - 1].category.id != service.category.id);
        final row = Arrival(key: ValueKey(service.id), index: index, child: _PriceRow(service));
        return opensCategory
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [SectionTitle(service.category.name, quiet: true), row],
              )
            : row;
      },
    ),
  );
}

/// One service with its delivery time and its price. A tap opens its order form.
class _PriceRow extends ConsumerWidget {
  const _PriceRow(this.service);

  static const plate = 42.0;

  final MerchantService service;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final large = context.largeText;
    final art = ServiceArt(type: service.type, title: service.name);
    final time = service.delivery.time;
    final price = Text(moneyText(ref, service.price), style: AppType.buttonSmall.tabular);
    return Pressable(
      onTap: () => Go.of(context).orderAgain(service.id),
      row: true,
      radius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.navigationLine)),
        ),
        child: Row(
          children: [
            Plate(
              size: plate,
              fills: art.fills,
              line: true,
              child: art.picture(width: plate),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    service.name,
                    maxLines: large ? null : 2,
                    overflow: large ? null : TextOverflow.ellipsis,
                    style: AppType.service,
                  ),
                  if (time.isNotEmpty) Text(time, style: AppType.small.copyWith(color: colors.inkFaint)),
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
}

class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) {
    final height = math.max(68.0, 20 + context.lineOf(AppType.service) + context.lineOf(AppType.small));
    return Column(
      children: [
        for (var i = 0; i < 6; i++)
          SizedBox(
            height: height,
            child: const Row(
              children: [
                Bone(width: _PriceRow.plate, height: _PriceRow.plate, radius: 12),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 9,
                    children: [
                      FractionallySizedBox(widthFactor: 0.86, child: Bone()),
                      Bone(width: 64, height: 10),
                    ],
                  ),
                ),
                SizedBox(width: 12),
                Bone(width: 52, height: 14),
              ],
            ),
          ),
      ],
    );
  }
}
