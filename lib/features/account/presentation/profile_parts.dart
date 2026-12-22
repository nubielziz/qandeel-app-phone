import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The title of a part of a settings page, with a sentence under it.
class PartTitle extends StatelessWidget {
  const PartTitle(this.title, {required this.note, super.key});

  final String title;
  final String note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(Text(title, style: AppType.subheading)),
        const SizedBox(height: 2),
        Text(note, style: AppType.small.copyWith(color: context.colors.inkSoft)),
      ],
    ),
  );
}

/// What an account or a key is, row by row, on one card. The lines between the rows do not reach its edges.
class DetailsCard extends StatelessWidget {
  const DetailsCard({required this.rows, super.key, this.head}) : _rowHeight = 48, _edge = 4, _end = _side;

  /// For rows of two lines with an icon button at their end. The button brings its own margin: its icon stands on the
  /// line of the content, and all of its 48 dp take a tap.
  const DetailsCard.withButtons({required this.rows, super.key})
    : head = null,
      _rowHeight = 63,
      _edge = 2,
      _end = _side - 12;

  static const _side = 16.0;

  /// Above the rows, for example the name of a key.
  final Widget? head;
  final List<Widget> rows;

  /// The least height of a row with the line under it.
  final double _rowHeight;

  /// Over the first and under the last row.
  final double _edge;

  /// Between the rows and the end of the card.
  final double _end;

  @override
  Widget build(BuildContext context) => Surface(
    padding: head == null ? EdgeInsets.symmetric(vertical: _edge) : const EdgeInsets.only(top: 16, bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (head case final head?) Padding(padding: const EdgeInsets.fromLTRB(_side, 0, _side, 10), child: head),
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            Container(
              height: 1,
              margin: const EdgeInsets.symmetric(horizontal: _side),
              color: context.colors.line,
            ),
          Container(
            constraints: BoxConstraints(minHeight: _rowHeight - (index == rows.length - 1 ? 0 : 1)),
            padding: EdgeInsets.only(left: _side, right: _end),
            alignment: Alignment.center,
            child: row,
          ),
        ],
      ],
    ),
  );
}
