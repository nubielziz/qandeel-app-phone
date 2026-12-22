import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/overview.dart';
import 'package:imei_hub/features/catalog/presentation/categories_sheet.dart';
import 'package:imei_hub/features/catalog/presentation/services_filters.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// Lets the person filter and sort [query]. Answers the list they want, or null when the sheet was closed.
///
/// [plain] is what the list is without any filter.
Future<CatalogQuery?> showServicesFilterSheet(
  BuildContext context, {
  required CatalogQuery query,
  required CatalogQuery plain,
}) => showSheet<CatalogQuery>(
  context,
  label: 'Filter and sort',
  builder: (context) => _FilterForm(query: query, plain: plain),
);

class _FilterForm extends ConsumerStatefulWidget {
  const _FilterForm({required this.query, required this.plain});

  final CatalogQuery query;
  final CatalogQuery plain;

  @override
  ConsumerState<_FilterForm> createState() => _FilterFormState();
}

class _FilterFormState extends ConsumerState<_FilterForm> {
  late CatalogQuery _draft = widget.query;
  late final _from = TextEditingController(text: '${widget.query.minPrice ?? ''}');
  late final _to = TextEditingController(text: '${widget.query.maxPrice ?? ''}');

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  static int? _wholeOf(TextEditingController field) => int.tryParse(latinDigits(field.text.trim()));

  void _change(CatalogQuery query) => setState(() => _draft = query);

  Future<void> _chooseSort({required bool byPrice}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final sort = await showChoiceSheet(
      context,
      title: 'Sort by',
      choices: [
        for (final sort in ServiceSort.offered(search: _draft.isSearch))
          if (byPrice || (sort != ServiceSort.priceAsc && sort != ServiceSort.priceDesc))
            (value: sort, label: nameOfSort(sort)),
      ],
      chosen: _draft.sort,
    );
    if (sort != null && mounted) _change(_draft.changed(sort: sort));
  }

  void _choose(Widget sheet, String label) {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(showSheet<void>(context, label: label, list: true, builder: (context) => sheet));
  }

  @override
  Widget build(BuildContext context) {
    // A merchant pays other prices than the ones the shop would filter and sort by.
    final byPrice = ref.watch(publicPricesShownProvider);
    final currency = ref.watch(currencyProvider).value?.code;
    return SheetMessage(
      title: 'Filter and sort',
      actions: [
        AppButton(
          'Show services',
          onTap: () => Navigator.pop(
            context,
            byPrice ? _draft.changed(price: (min: _wholeOf(_from), max: _wholeOf(_to))) : _draft,
          ),
        ),
        AppButton('Clear all', kind: ButtonKind.text, onTap: () => Navigator.pop(context, widget.plain)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          ChoiceField(
            label: 'Sort by',
            value: nameOfSort(_draft.sort),
            onTap: () => unawaited(_chooseSort(byPrice: byPrice)),
          ),
          if (byPrice) _price(context, currency),
          _several(
            'Brand',
            _draft.brands,
            _NameList(
              title: 'Brand',
              hint: 'Find a brand',
              namesOf: (overview) => overview.brands,
              chosen: _draft.brands,
              onChanged: (brands) => _change(_draft.changed(brands: brands)),
            ),
          ),
          _several(
            'Carrier',
            _draft.networks,
            _NameList(
              title: 'Carrier',
              hint: 'Find a carrier',
              namesOf: (overview) => overview.networks,
              chosen: _draft.networks,
              onChanged: (networks) => _change(_draft.changed(networks: networks)),
            ),
          ),
          _several(
            'Country',
            [for (final code in _draft.countries) countryName(code)],
            _CheckList(
              title: 'Country',
              hint: 'Find a country',
              rows: [for (final country in countries) (value: country.code, name: country.name, count: null)],
              leadingOf: (code) => Flag(code, size: 30),
              chosen: _draft.countries,
              onChanged: (codes) => _change(_draft.changed(countries: codes)),
            ),
          ),
          RowGroup(
            children: [
              SwitchRow(
                title: 'In stock only',
                icon: LucideIcons.packageOpen,
                on: _draft.inStockOnly,
                onChanged: (on) => _change(_draft.changed(inStockOnly: on)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _several(String label, List<String> chosen, Widget sheet) => ChoiceField(
    label: label,
    hint: 'All',
    value: switch (chosen) {
      [] => null,
      [final one] => one,
      [final one, final other] => '$one, $other',
      [final first, ...final rest] => '$first and ${rest.length} more',
    },
    onTap: () => _choose(sheet, label),
  );

  Widget _price(BuildContext context, String? currency) {
    final unit = currency == null ? '' : ' ($currency)';
    final fields = [
      for (final (label, controller, action) in [
        ('Price from', _from, TextInputAction.next),
        ('Price to', _to, TextInputAction.done),
      ])
        AppField(
          controller: controller,
          label: '$label$unit',
          keyboard: TextInputType.number,
          action: action,
          style: AppType.input.tabular,
          formatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9\u0660-\u0669\u06f0-\u06f9]')),
            LengthLimitingTextInputFormatter(9),
          ],
        ),
    ];
    return context.largeText
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: fields)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [for (final field in fields) Expanded(child: field)],
          );
  }
}

/// The brands or the carriers of the catalog with their services, the most services first.
class _NameList extends ConsumerWidget {
  const _NameList({
    required this.title,
    required this.hint,
    required this.namesOf,
    required this.chosen,
    required this.onChanged,
  });

  final String title;
  final String hint;
  final List<NameCount> Function(CatalogOverview overview) namesOf;
  final List<String> chosen;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void retry() => unawaited(refreshOrTell(context, ref.read(catalogOverviewProvider.notifier).refresh));
    final overview = ref.watch(catalogOverviewProvider);
    if (overview.value case final overview?) {
      final names = namesOf(overview);
      return _CheckList(
        title: title,
        hint: hint,
        rows: [
          // A name that came with a link and that no service has now can still be taken away.
          for (final name in chosen)
            if (!names.any((known) => known.name == name)) (value: name, name: name, count: null),
          for (final (:name, :count) in names) (value: name, name: name, count: count),
        ],
        chosen: chosen,
        onChanged: onChanged,
      );
    }
    return ListSheet(
      title: title,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, ListSheet.endOf(context)),
        child: Loaded(
          overview,
          waiting: Breathing(label: 'Loading $title', child: const RowBones(count: 6)),
          onRetry: retry,
          builder: (_) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}

typedef _CheckEntry = ({String value, String name, int? count});

/// A long list with a search, in which several entries can be on. Each tap counts at once; closing the sheet keeps it.
class _CheckList extends StatefulWidget {
  const _CheckList({
    required this.title,
    required this.hint,
    required this.rows,
    required this.chosen,
    required this.onChanged,
    this.leadingOf,
  });

  final String title;
  final String hint;
  final List<_CheckEntry> rows;
  final List<String> chosen;
  final ValueChanged<List<String>> onChanged;
  final Widget Function(String value)? leadingOf;

  @override
  State<_CheckList> createState() => _CheckListState();
}

class _CheckListState extends State<_CheckList> {
  /// A search takes no more values of one filter.
  static const _most = 20;

  final _typed = TextEditingController();
  late final Set<String> _chosen = {...widget.chosen};

  /// What was on when the list opened stands first and keeps its place, so that nothing moves under the finger.
  late final List<_CheckEntry> _rows = [
    ...widget.rows.where((row) => _chosen.contains(row.value)),
    ...widget.rows.where((row) => !_chosen.contains(row.value)),
  ];

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _toggle(String value) {
    setState(() => _chosen.remove(value) || _chosen.add(value));
    widget.onChanged([..._chosen]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final wanted = foldName(_typed.text.trim());
    final rows = _rows.where((row) => foldName(row.name).contains(wanted)).toList();
    return ListSheet(
      title: widget.title,
      search: SearchBox(controller: _typed, hint: widget.hint, onChanged: (_) => setState(() {})),
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  wanted.isEmpty
                      ? 'There is nothing to choose from.'
                      : 'Nothing matches. Check the spelling or try fewer letters.',
                  style: AppType.body.copyWith(color: colors.inkSoft),
                ),
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.fromLTRB(10, 0, 10, ListSheet.endOf(context)),
              itemCount: rows.length + 1,
              itemBuilder: (context, index) => index == 0 ? _limit(colors) : _row(context, rows[index - 1], colors),
            ),
    );
  }

  Widget _limit(AppColors colors) => _chosen.length < _most
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text('Choose $_most at most.', style: AppType.small.copyWith(color: colors.inkSoft)),
          ),
        );

  Widget _row(BuildContext context, _CheckEntry row, AppColors colors) {
    final on = _chosen.contains(row.value);
    final corners = BorderRadius.circular(16);
    return Pressable(
      onTap: on || _chosen.length < _most ? () => _toggle(row.value) : null,
      button: false,
      checked: on,
      row: true,
      radius: corners,
      child: Container(
        constraints: BoxConstraints(minHeight: math.max(56, context.lineOf(AppType.input) + 24)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            if (widget.leadingOf?.call(row.value) case final leading?) ...[leading, const SizedBox(width: 13)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(row.name, style: AppType.input),
                  if (row.count case final count?)
                    Text(serviceCountText(count), style: AppType.small.copyWith(color: colors.inkFaint)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            CheckPicture(on: on),
          ],
        ),
      ),
    );
  }
}
