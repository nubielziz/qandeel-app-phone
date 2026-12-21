import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';

part 'invoice_filter.freezed.dart';

/// The orders the list of invoices can have.
enum InvoiceSort {
  newest('createdAt', SortOrder.desc),
  oldest('createdAt', SortOrder.asc),
  totalDown('total', SortOrder.desc),
  totalUp('total', SortOrder.asc);

  const InvoiceSort(this.field, this.order);

  final String field;
  final SortOrder order;
}

/// Which invoices are listed.
@freezed
abstract class InvoiceFilter with _$InvoiceFilter {
  const factory InvoiceFilter({
    InvoiceStatus? status,

    /// A person chooses between top-ups and manual invoices.
    InvoiceKind? kind,
    @Default('') String search,
    @Default(InvoiceSort.newest) InvoiceSort sort,
  }) = _InvoiceFilter;

  const InvoiceFilter._();

  /// The filters of the list route. The kind `statement` is not offered, so it is never sent.
  Query get filters => {'status': status?.wire, 'kind': kind == InvoiceKind.statement ? null : kind?.wire};
}
