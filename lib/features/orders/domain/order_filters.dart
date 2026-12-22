import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/format/text.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'order_filters.freezed.dart';

enum OrderSort {
  newest('createdAt', SortOrder.desc),
  oldest('createdAt', SortOrder.asc),
  totalDown('totalPrice', SortOrder.desc),
  totalUp('totalPrice', SortOrder.asc);

  const OrderSort(this._field, this._direction);

  final String _field;
  final SortOrder _direction;
}

/// The longest search text the API takes.
const _maxSearch = 200;

/// Which orders of a merchant are listed, and in which order.
@freezed
abstract class MerchantOrderFilter with _$MerchantOrderFilter {
  const MerchantOrderFilter._();

  const factory MerchantOrderFilter({
    /// Any of these; all of them when it is empty.
    @Default(<OrderStatus>{}) Set<OrderStatus> statuses,
    ServiceType? type,
    @Default('') String search,

    /// The first and the last day of the range as `YYYY-MM-DD`, in UTC; anything else does not narrow the list.
    @Default('') String from,
    @Default('') String to,
    @Default(OrderSort.newest) OrderSort sort,
  }) = _MerchantOrderFilter;

  /// The query of one page of the list.
  Query query({required int start, required int limit}) {
    return listQuery(
      start: start,
      limit: limit,
      sort: [(sort._field, sort._direction)],
      search: cutText(search.trim(), _maxSearch),
      filters: {
        'status': statuses.map((status) => status.wire),
        'type': type?.wire,
        'createdAt_gte': _isCalendarDay(from) ? '${from}T00:00:00.000Z' : null,
        'createdAt_lte': _isCalendarDay(to) ? '${to}T23:59:59.999Z' : null,
      },
    );
  }

  /// The query of the CSV file: the same orders in the same order, all of them.
  Query get exportQuery => query(start: 0, limit: 0)
    ..remove('_start')
    ..remove('_end');
}

/// The query of one page of a retail account's orders of any of these [statuses], or of all; the API lists the newest first.
Query retailOrdersQuery(Set<OrderStatus> statuses, {required int start, required int limit}) =>
    listQuery(start: start, limit: limit, filters: {'status': statuses.map((status) => status.wire)});

bool _isCalendarDay(String day) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(day);
  if (match == null) return false;
  final [year, month, date] = [for (var part = 1; part <= 3; part++) int.parse(match[part]!)];
  // A day that does not exist rolls over into another month.
  final real = DateTime.utc(year, month, date);
  return real.month == month && real.day == date;
}

/// What the API is asked for when a person typed [text]: "#1042" and "Order #1042" are the order 1042, and an IMEI may have spaces
/// and dashes.
String orderSearch(String text) {
  final plain = latinDigits(text).trim().replaceFirst(RegExp(r'^(?:order\s*)?#\s*', caseSensitive: false), '');
  final digits = plain.replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^\d+$').hasMatch(digits) ? digits : plain;
}
