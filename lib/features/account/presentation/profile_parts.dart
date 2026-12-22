import 'package:flutter/widgets.dart';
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
        Semantics(header: true, child: Text(title, style: AppType.subheading)),
        const SizedBox(height: 2),
        Text(note, style: AppType.small.copyWith(color: context.colors.inkSoft)),
      ],
    ),
  );
}

/// What an account or a key is, row by row, on one card. The lines between the rows do not reach its edges.
class DetailsCard extends StatelessWidget {
  const DetailsCard({required this.rows, super.key, this.head, this.rowHeight = 48});

  /// Above the rows, for example the name of a key.
  final Widget? head;
  final List<Widget> rows;

  /// The least height of a row.
  final double rowHeight;

  @override
  Widget build(BuildContext context) => Surface(
    padding: EdgeInsets.fromLTRB(16, head == null ? 4 : 16, 16, head == null ? 4 : 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (head case final head?) ...[head, const SizedBox(height: 10)],
        for (final (index, row) in rows.indexed)
          Container(
            constraints: BoxConstraints(minHeight: rowHeight),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: index == rows.length - 1 ? null : Border(bottom: BorderSide(color: context.colors.line)),
            ),
            child: row,
          ),
      ],
    ),
  );
}
