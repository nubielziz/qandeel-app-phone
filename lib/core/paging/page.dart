import 'package:meta/meta.dart';

/// One page of a list and how many rows the whole list has.
@immutable
final class Page<T> {
  const Page({required this.items, required this.total});

  final List<T> items;
  final int total;

  Page<R> map<R>(R Function(T item) convert) => Page(items: [for (final item in items) convert(item)], total: total);
}
