import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/catalog/application/merchant_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/chosen_categories.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// What the person took from the sheet: one category, or null for all of them.
typedef CategoryChoice = ({CatalogCategory? category});

/// Lets the person choose a category. Answers null when the sheet was closed.
///
/// [query] is the list it is for: its own category is marked, and a search counts its matches in place of the services.
///
/// With [types] only the categories of these are offered. With [priceList] they are those of the merchant's own list, which holds
/// more than the shop shows.
Future<CategoryChoice?> showCategoriesSheet(
  BuildContext context,
  CatalogQuery query, {
  List<ServiceType> types = const [],
  bool priceList = false,
}) => showSheet<CategoryChoice>(
  context,
  label: 'Categories',
  list: true,
  builder: (context) => _CategoryList(query, types, priceList: priceList),
);

/// "1 service", "1,200 services".
String serviceCountText(int count) => count == 1 ? '1 service' : '${formatNumber(count)} services';

/// How a category is pictured: the logo its name says, else the picture of its kind.
ServiceArt artOfCategory(CatalogCategory category) => ServiceArt(type: category.type, title: category.name);

/// A heading, a category, or with neither the row that takes all of them.
typedef _Line = ({String? heading, CategoryEntry? entry});

class _CategoryList extends ConsumerStatefulWidget {
  const _CategoryList(this.query, this.types, {required this.priceList});

  final CatalogQuery query;
  final List<ServiceType> types;
  final bool priceList;

  @override
  ConsumerState<_CategoryList> createState() => _CategoryListState();
}

class _CategoryListState extends ConsumerState<_CategoryList> {
  final _typed = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _typed.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Set<int> get _chosen => {for (final category in widget.query.categories) ?category.id};

  String get _wanted => _typed.text.trim().toLowerCase();

  void _find(String _) {
    setState(() {});
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// The numbers beside the categories that have a row. Null is a number nobody knows.
  Map<int, int?> _countsOf(List<CategoryEntry> entries) {
    final query = widget.query;
    final rows = menuCategories(
      [for (final entry in entries) entry.category],
      types: widget.types,
      chosen: _chosen,
      searching: query.isSearch,
      matches: query.isSearch ? ref.watch(catalogSearchInfoProvider(query))?.categoryMatches : null,
    );
    return {for (final row in rows) row.category.id: row.count};
  }

  /// The top categories, then the others from "#" to "Z", each under its letter.
  List<_Line> _linesOf(List<CategoryEntry> entries, List<CategoryEntry> top, Map<int, int?> counts) {
    final wanted = _wanted;
    bool isShown(CategoryEntry entry) =>
        counts.containsKey(entry.category.id) &&
        (entry.name.toLowerCase().contains(wanted) || entry.category.name.toLowerCase().contains(wanted));
    final first = top.where(isShown).toList();
    final above = {for (final entry in top) entry.category.id};
    final others = [
      for (final entry in entries)
        if (!above.contains(entry.category.id) && isShown(entry)) (_letterOf(entry.name), entry),
    ]..sort((a, b) => '${a.$1}${a.$2.name}'.toLowerCase().compareTo('${b.$1}${b.$2.name}'.toLowerCase()));
    String? letter;
    return [
      if (wanted.isEmpty && widget.query.categories.isNotEmpty) (heading: null, entry: null),
      if (first.isNotEmpty) (heading: 'Top categories', entry: null),
      for (final entry in first) (heading: null, entry: entry),
      for (final (initial, entry) in others) ...[
        if (initial != letter) (heading: letter = initial, entry: null),
        (heading: null, entry: entry),
      ],
    ];
  }

  static String _letterOf(String name) {
    final letter = name.trimLeft().characters.firstOrNull?.toUpperCase() ?? '';
    return RegExp(r'^[A-Z]$').hasMatch(letter) ? letter : '#';
  }

  @override
  Widget build(BuildContext context) {
    final own = widget.priceList;
    final top = own ? const <CategoryEntry>[] : ref.watch(topCategoriesProvider).value ?? const [];
    return ListSheet(
      title: 'Categories',
      search: SearchBox(controller: _typed, hint: 'Find a category', onChanged: _find),
      child: Loaded(
        own
            ? ref
                  .watch(merchantCategoriesProvider)
                  .whenData((categories) => categoriesChosenFirst(categories, const []))
            : ref.watch(categoriesChosenFirstProvider),
        waiting: const _Bones(),
        onRetry: _retry,
        failure: (failure) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, ListSheet.endOf(context)),
          child: FailureMessage(failure, onRetry: _retry),
        ),
        builder: (entries) {
          final counts = _countsOf(entries);
          final lines = _linesOf(entries, top, counts);
          return lines.isEmpty ? _nothing(context) : _FastScroll(controller: _scroll, child: _list(lines, counts));
        },
      ),
    );
  }

  Future<void> _retry() => refreshOrTell(
    context,
    widget.priceList
        ? ref.read(merchantCategoriesProvider.notifier).refresh
        : ref.read(catalogCategoriesProvider.notifier).refresh,
  );

  Widget _nothing(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 28, 40, 34),
    child: Semantics(
      liveRegion: true,
      child: Text(
        _wanted.isEmpty
            ? 'No services are listed yet.'
            : 'No category matches. Check the spelling or try fewer letters.',
        style: AppType.body.copyWith(color: context.colors.inkSoft),
      ),
    ),
  );

  Widget _list(List<_Line> lines, Map<int, int?> counts) => ListView.builder(
    controller: _scroll,
    padding: EdgeInsets.fromLTRB(16, 0, _FastScroll.width, ListSheet.endOf(context) + 10),
    itemCount: lines.length,
    // The fast scroll needs the true length of the list. With a large text the names take as many lines as they need.
    itemExtentBuilder: context.largeText
        ? null
        : (index, _) => lines[index].heading == null ? _CategoryRow.heightOf(context) : _Heading.heightOf(context),
    itemBuilder: (context, index) => switch (lines[index]) {
      (:final heading?, entry: _) => _Heading(heading),
      (heading: _, :final entry?) => _CategoryRow(
        name: entry.name,
        count: counts[entry.category.id],
        art: artOfCategory(entry.category),
        label: entry.label == null ? null : LabelMark(entry.label!),
        chosen: _chosen.contains(entry.category.id),
        onTap: () => Navigator.pop(context, (category: entry.category)),
      ),
      _ => _CategoryRow(name: 'All categories', onTap: () => Navigator.pop(context, (category: null))),
    },
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  static double heightOf(BuildContext context) => 20 + context.lineOf(AppType.smallStrong);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Heading(Text(text, style: AppType.smallStrong.copyWith(color: context.colors.inkFaint))),
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.name, required this.onTap, this.count, this.art, this.label, this.chosen = false});

  final String name;
  final int? count;

  /// Null for the row of all categories, which has an icon.
  final ServiceArt? art;
  final Widget? label;
  final bool chosen;
  final VoidCallback onTap;

  static const _plate = 42.0;

  static double heightOf(BuildContext context) =>
      math.max(61, 13 + context.lineOf(AppType.bodyStrong) + context.lineOf(AppType.small));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final large = context.largeText;
    final art = this.art;
    return Pressable(
      onTap: onTap,
      row: true,
      selected: chosen,
      radius: BorderRadius.circular(12),
      child: Container(
        constraints: BoxConstraints(minHeight: heightOf(context)),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.navigationLine)),
        ),
        child: Row(
          children: [
            Plate(
              size: _plate,
              fills: art?.fills ?? false,
              line: true,
              child: art?.picture(width: _plate) ?? const AppIcon(LucideIcons.layoutGrid, color: AppColors.launch),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (large) const SizedBox(height: 6),
                  Text(
                    name,
                    maxLines: large ? null : 1,
                    overflow: large ? null : TextOverflow.ellipsis,
                    style: AppType.bodyStrong,
                  ),
                  if (count case final count?)
                    Text(serviceCountText(count), style: AppType.small.copyWith(color: colors.inkFaint)),
                  if (large) ...[?label, const SizedBox(height: 6)],
                ],
              ),
            ),
            if (label case final label? when !large) ...[const SizedBox(width: 12), label],
            if (chosen) ...[
              const SizedBox(width: 10),
              AppIcon(LucideIcons.check, size: 21, stroke: 2.6, color: colors.accentInk),
            ],
          ],
        ),
      ),
    );
  }
}

class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading the categories',
    child: ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 39, _FastScroll.width, 0),
      physics: const NeverScrollableScrollPhysics(),
      itemExtent: _CategoryRow.heightOf(context),
      itemBuilder: (context, _) => const Row(
        children: [
          Bone(width: 42, height: 42, radius: 12),
          SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [Bone(width: 148), Bone(width: 72, height: 10)],
          ),
        ],
      ),
    ),
  );
}

/// The half circle at the right edge that runs through a long list: it stands where the list is, and pulls it along with a finger.
class _FastScroll extends StatefulWidget {
  const _FastScroll({required this.controller, required this.child});

  /// The free strip beside the rows, in which it takes the finger.
  static const width = 40.0;

  final ScrollController controller;
  final Widget child;

  @override
  State<_FastScroll> createState() => _FastScrollState();
}

class _FastScrollState extends State<_FastScroll> {
  static const _size = Size(30, 52);

  /// The way of the handle starts and ends clear of the corners of the sheet.
  static const _above = 82.0;
  static const _below = 34.0;

  ScrollMetrics? _list;

  bool _follow(Notification note) {
    final list = switch (note) {
      ScrollMetricsNotification(:final metrics) || ScrollUpdateNotification(:final metrics) => metrics,
      _ => null,
    };
    if (list != null) setState(() => _list = list);
    return false;
  }

  void _pull(double down, double way) {
    final list = widget.controller.position;
    widget.controller.jumpTo((list.pixels + down / way * list.maxScrollExtent).clamp(0, list.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final list = _list;
      final way = room.maxHeight - _above - _below - _size.height;
      final needed = list != null && way > 0 && list.maxScrollExtent > list.viewportDimension / 2;
      return Stack(
        children: [
          NotificationListener<Notification>(onNotification: _follow, child: widget.child),
          if (needed)
            Positioned(
              right: 0,
              top: _above + way * (list.pixels / list.maxScrollExtent).clamp(0, 1),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onVerticalDragUpdate: (drag) => _pull(drag.delta.dy, way),
                child: const SizedBox(
                  width: _FastScroll.width,
                  child: Align(alignment: Alignment.centerRight, child: _Handle(_size)),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Handle extends StatelessWidget {
  const _Handle(this.size);

  final Size size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const corners = BorderRadius.horizontal(left: Radius.circular(26));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.over,
        borderRadius: corners,
        boxShadow: [
          ...colors.floatShadow,
          BoxShadow(color: colors.navigationLine, spreadRadius: 1),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: TopLight(corners, colors.sheen),
        child: SizedBox.fromSize(
          size: size,
          child: Center(child: AppIcon(LucideIcons.chevronsUpDown, size: 18, color: colors.inkSoft)),
        ),
      ),
    );
  }
}
