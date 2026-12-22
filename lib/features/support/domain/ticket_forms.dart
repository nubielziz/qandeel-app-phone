import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/url_text.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/core/validation/person_checks.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';

part 'ticket_forms.freezed.dart';

/// The longest texts the API takes.
const ticketSubjectMax = 150;
const ticketMessageMax = 4000;
const ticketNameMax = 100;
const _emailMax = 254;

/// The token of an order is as long as this.
const _orderTokenMin = 16;
const _orderTokenMax = 128;

final _orderAddress = RegExp(r'/(?:account/orders|track)/([^/?#\s]+)');

/// The tracking token in what a person pastes: the address of the order page, an old tracking link, or the token itself.
String orderTokenFrom(String input) {
  final text = input.trim();
  final raw = _orderAddress.firstMatch(text)?.group(1) ?? text;
  return percentDecoded(raw) ?? raw;
}

/// A new ticket without an account, as typed. The email may be left out when an order is named.
@Freezed(toStringOverride: false)
sealed class GuestTicketForm with _$GuestTicketForm {
  const GuestTicketForm._();

  const factory GuestTicketForm({
    @Default('') String email,
    @Default('') String name,
    @Default('') String subject,
    @Default('') String message,
    @Default(TicketCategory.other) TicketCategory category,

    /// The order box, see [orderTokenFrom].
    @Default('') String order,
  }) = _GuestTicketForm;

  String get orderToken => orderTokenFrom(order);

  /// What stands in the way, field by field; empty when the form can be sent.
  List<FieldFailure> check() {
    final token = orderToken;
    final address = email.trim();
    return [
      if (token.isEmpty || address.isNotEmpty)
        if (checkEmail(address) case final issue?) _failure('email', issue),
      if (address.length > _emailMax) const FieldFailure(field: 'email', code: 'too_long'),
      if (cleanName(name).length > ticketNameMax) const FieldFailure(field: 'name', code: 'too_long'),
      ..._checkText('subject', subject, ticketSubjectMax),
      ..._checkText('message', message, ticketMessageMax),
      if (token.isNotEmpty && (token.length < _orderTokenMin || token.length > _orderTokenMax))
        const FieldFailure(field: 'orderToken', code: 'order_link'),
    ];
  }
}

/// A new ticket of an account, as typed.
@Freezed(toStringOverride: false)
sealed class AccountTicketForm with _$AccountTicketForm {
  const AccountTicketForm._();

  const factory AccountTicketForm({
    @Default('') String subject,
    @Default('') String message,
    @Default(TicketCategory.other) TicketCategory category,

    /// The order chosen for the ticket, maybe before the screen knew the orders.
    int? orderId,

    /// The orders that can be chosen; [orderId] counts only when it is one of them.
    @Default(<int>{}) Set<int> orderChoices,
  }) = _AccountTicketForm;

  int? get chosenOrderId => orderChoices.contains(orderId) ? orderId : null;

  /// What stands in the way; the message may be empty only when the ticket carries a file.
  List<FieldFailure> check({required bool hasFiles}) => [
    ..._checkText('subject', subject, ticketSubjectMax),
    if (!hasFiles || message.trim().isNotEmpty) ..._checkText('message', message, ticketMessageMax),
  ];
}

/// What became of a new ticket. [page] is where it is read; it is null for a guest without an order, who gets its link at
/// [email] or, when that is empty too, at the address of the order.
@Freezed(toStringOverride: false)
sealed class SentTicket with _$SentTicket {
  const factory SentTicket({required String number, required AppDestination? page, @Default('') String email}) =
      _SentTicket;
}

/// The refusal of a new ticket in the words of its form.
Failure newTicketFailure(Failure failure) {
  if (failure is! ApiFailure) return failure;
  if (failure.isRateLimited) {
    return ApiFailure(status: 429, code: 'TICKET_LIMIT', requestId: failure.requestId, retryAfter: failure.retryAfter);
  }
  if (failure.field('orderToken') == null) return failure;
  return ApiFailure(
    status: failure.status,
    code: failure.code,
    requestId: failure.requestId,
    fields: [
      for (final field in failure.fields)
        field.field == 'orderToken' ? const FieldFailure(field: 'orderToken', code: 'order_link') : field,
    ],
  );
}

List<FieldFailure> _checkText(String field, String typed, int max) {
  final text = typed.trim();
  return [
    if (text.isEmpty) FieldFailure(field: field, code: 'required'),
    if (text.length > max) FieldFailure(field: field, code: 'too_long'),
  ];
}

FieldFailure _failure(String field, FieldIssue issue) => FieldFailure(field: field, code: issue.code);
