import 'package:meta/meta.dart';

/// One page of a list and how many rows the whole list has.
@immutable
final class Page<T> {
  const Page({required this.items, required this.total, this.nextStart});

  final List<T> items;
  final int total;

  /// Where the next page starts, for a list whose pages can hold fewer rows than were asked for (the search). Null: right after
  /// [items]. [total] or more: this is the last page.
  final int? nextStart;

  /// An empty page is the end of the list, whatever [total] says: the list got shorter meanwhile.
  bool get isEnd => items.isEmpty && nextStart == null;
}
