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

  /// Opens the whole list at the chosen country. A search has a list of its own, which starts at its best answer.
  ScrollController? _atChosen;

  /// With a large text a name has two lines and its calling code stands under it.
  double get _rowHeight {
    if (!context.largeText) return math.max(56, 2 * context.lineOf(AppType.input) + 4);
    final code = widget.countries.firstOrNull is DialCountry ? context.lineOf(AppType.body) : 0;
    return 2 * context.lineOf(AppType.input) + code + 16;
  }

  /// A few rows stand above the chosen one, as far as the list goes.
  ScrollController _open(double room) {
    final height = _rowHeight;
    final place = widget.countries.indexWhere((country) => country.code == widget.chosen);
    final end = widget.countries.length * height + ListSheet.endOf(context) - room;
    return ScrollController(initialScrollOffset: math.max(0, math.min((place - 3) * height, end)));
  }

  @override
  void dispose() {
    _atChosen?.dispose();
    _query.dispose();
    super.dispose();
  }

  void _search(String text) {
    setState(() {});
    final found = searchCountries(widget.countries, text).length;
    SemanticsService.sendAnnouncement(View.of(context), switch (found) {
      0 => _nothing,
      1 => '1 country',
      _ => '$found countries',
    }, Directionality.of(context));
  }

  static const _nothing = 'No country found.';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final wanted = _query.text.trim();
    final rows = searchCountries(widget.countries, wanted);
    return ListSheet(
      title: 'Country / Region',
      search: SearchBox(controller: _query, hint: 'Search countries', onChanged: _search),
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Text(
                _nothing,
                textAlign: TextAlign.center,
                style: AppType.body.copyWith(color: colors.inkSoft),
              ),
            )
          : LayoutBuilder(
              builder: (context, room) => ListView.builder(
                key: ValueKey(wanted),
                controller: wanted.isEmpty ? _atChosen ??= _open(room.maxHeight) : null,
                padding: EdgeInsets.fromLTRB(10, 0, 10, ListSheet.endOf(context)),
                itemExtent: _rowHeight,
                itemCount: rows.length,
                itemBuilder: (context, index) => _row(rows[index], colors),
              ),
            ),
    );
  }

  Widget _row(Country country, AppColors colors) {
    final on = country.code == widget.chosen;
    final corners = BorderRadius.circular(16);
    final large = context.largeText;
    final code = switch (country) {
      DialCountry(:final dialLabel) => Text(dialLabel, style: AppType.body.tabular.copyWith(color: colors.inkFaint)),
      _ => null,
    };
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
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    country.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: on ? AppType.input.copyWith(fontWeight: FontWeight.w700) : AppType.input,
                  ),
                  if (large) ?code,
                ],
              ),
            ),
            if (code != null && !large) ...[const SizedBox(width: 10), code],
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
