import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/format/text.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/validation/field_issue.dart';

part 'statement.freezed.dart';

/// One movement of a balance.
@freezed
abstract class StatementLine with _$StatementLine {
  const factory StatementLine({
    required int id,

    /// The ledger's word; [statementKindName] gives its name.
    required String kind,

    /// The description of a merchant's line. A retail line never has one: there it may be a note of staff.
    required String? memo,
    required int? orderId,

    /// Signed from the account's own side.
    required Money amount,
    required Money balanceAfter,
    required DateTime createdAt,
  }) = _StatementLine;

  const StatementLine._();

  /// How the order of the line is named to the customer (`SF-12`), or null.
  String? get orderName => orderId == null ? null : 'SF-$orderId';
}

const _retailKinds = {
  'deposit': 'Top-up',
  'b2c_payment': 'Order payment',
  'refund': 'Refund',
  'adjustment': 'Adjustment',
  'chargeback': 'Reversed payment',
  'wallet_transfer': 'Balance transfer',
};

const _merchantKinds = {
  'deposit': 'Deposit',
  'withdrawal': 'Withdrawal',
  'order_hold': 'Order charge',
  'order_release': 'Order refund',
  'commission': 'Commission',
  'adjustment': 'Adjustment',
  'refund': 'Refund',
  'fee': 'Fee',
  'wallet_transfer': 'Balance transfer',
};

/// The name of a kind of statement line; a kind the app does not know is written from its word.
String statementKindName(AccountFamily family, String kind) =>
    (family.isMerchant ? _merchantKinds : _retailKinds)[kind] ?? humanizeKind(kind);

/// The days a retail statement is narrowed to, as `YYYY-MM-DD` in UTC. A text that is no day of the calendar is no limit.
@immutable
final class StatementRange {
  StatementRange({String? from, String? to}) : from = _day(from), to = _day(to);

  const StatementRange.all() : from = null, to = null;

  final String? from;
  final String? to;

  /// Set when the start is after the end: such a range is never asked for.
  FieldIssue? get issue => switch ((from, to)) {
    (final from?, final to?) when from.compareTo(to) > 0 => const FieldIssue('invalid_range'),
    _ => null,
  };

  /// From the first millisecond of the first day to the last one of the last day.
  Query get filters => {
    'createdAt_gte': from == null ? null : '${from}T00:00:00.000Z',
    'createdAt_lte': to == null ? null : '${to}T23:59:59.999Z',
  };

  @override
  bool operator ==(Object other) => other is StatementRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

String? _day(String? text) {
  if (text == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) return null;
  // A day past the end of its month is read as one of the next month, so it no longer says the same.
  final day = DateTime.tryParse('${text}T00:00:00Z');
  return day != null && day.toIso8601String().startsWith(text) ? text : null;
}
