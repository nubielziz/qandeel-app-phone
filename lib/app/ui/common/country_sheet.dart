import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/search_box.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/format/phone/country_search.dart';

/// Lets the person choose one of [countries]. Answers its code, or null when the sheet was closed. Rows of [DialCountry] show their
/// calling code too, and can be found by it.
Future<String?> showCountrySheet(BuildContext context, {required List<Country> countries, String? chosen}) =>
    showSheet<String>(
      context,
      label: 'Country / Region',
      list: true,
      builder: (context) => CountryList(countries: countries, chosen: chosen),
    );

/// The content of the sheet.
class CountryList extends StatefulWidget {
  const CountryList({required this.countries, super.key, this.chosen});

  final List<Country> countries;
  final String? chosen;

  @override
  State<CountryList> createState() => _CountryListState();
}

class _CountryListState extends State<CountryList> {
  final _query = TextEditingController();
  ScrollController? _scroll;

  double get _rowHeight => math.max(56, context.lineOf(AppType.input) * (context.largeText ? 2 : 1) + 24);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The list opens at the chosen country, with a few rows above it.
    final place = widget.countries.indexWhere((country) => country.code == widget.chosen);
    _scroll ??= ScrollController(initialScrollOffset: math.max(0, place - 3) * _rowHeight);
  }

  @override
  void dispose() {
    _scroll?.dispose();
    _query.dispose();
    super.dispose();
  }

  void _search(String text) {
    setState(() {});
    if (_scroll!.hasClients) _scroll!.jumpTo(0);
    final found = searchCountries(widget.countries, text).length;
    SemanticsService.sendAnnouncement(
      View.of(context),
      found == 1 ? '1 country' : '$found countries',
      Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rows = searchCountries(widget.countries, _query.text);
    return ListSheet(
      title: 'Country / Region',
      search: SearchBox(controller: _query, hint: 'Search countries', onChanged: _search),
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Text(
                'No country found.',
                textAlign: TextAlign.center,
                style: AppType.body.copyWith(color: colors.inkSoft),
              ),
            )
          : ListView.builder(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(10, 0, 10, ListSheet.endOf(context)),
              itemExtent: _rowHeight,
              itemCount: rows.length,
              itemBuilder: (context, index) => _row(rows[index], colors),
            ),
    );
  }

  Widget _row(Country country, AppColors colors) {
    final on = country.code == widget.chosen;
    final corners = BorderRadius.circular(16);
    return Pressable(
      onTap: () => Navigator.pop(context, country.code),
      radius: corners,
      row: true,
      selected: on,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: on ? colors.accentSoft : null, borderRadius: corners),
        child: Row(
          children: [
            Flag(country.code, size: 30),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                country.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: on ? AppType.input.copyWith(fontWeight: FontWeight.w700) : AppType.input,
              ),
            ),
            if (country case DialCountry(:final dialLabel)) ...[
              const SizedBox(width: 10),
              Text(dialLabel, style: AppType.body.tabular.copyWith(color: colors.inkFaint)),
            ],
            if (on) ...[
              const SizedBox(width: 10),
              AppIcon(LucideIcons.check, size: 21, stroke: 2.6, color: colors.accentInk),
            ],
          ],
        ),
      ),
    );
  }
}
