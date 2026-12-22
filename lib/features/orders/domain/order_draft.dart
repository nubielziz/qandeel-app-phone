import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'order_draft.freezed.dart';

/// The boxes of the order form, named as the API names them when it refuses one.
const quantityBox = 'quantity';
const fileBox = 'fileId';
String inputBox(String key) => 'inputs.$key';

/// What a merchant has entered to order one service, and what follows from it.
@freezed
abstract class OrderDraft with _$OrderDraft {
  const OrderDraft._();

  const factory OrderDraft({
    required MerchantServiceDetail detail,

    /// As typed.
    required String quantityText,

    /// As typed, by the key of the field.
    @Default(<String, String>{}) Map<String, String> values,

    /// The uploaded file of a file service.
    int? fileId,
  }) = _OrderDraft;

  /// The form of a service as it opens.
  static OrderDraft start(MerchantServiceDetail detail) =>
      OrderDraft(detail: detail, quantityText: '${detail.service.quantity.defaultQuantity}');

  QuantityRule get rule => detail.service.quantity;
  bool get takesFile => detail.service.type == ServiceType.file;

  /// Whether there is anything to enter: a field, a quantity to choose or a file.
  bool get needsDetails =>
      detail.fields.isNotEmpty || rule.mode is RangeQuantity || rule.mode is PackQuantity || takesFile;

  /// The quantity typed, or the default while what is typed is not one the service sells.
  int get quantity => rule.parse(quantityText) ?? rule.defaultQuantity;

  Money get total => detail.service.price * quantity;

  /// The field whose value names the order.
  OrderField? get mainField =>
      detail.fields.where((field) => field.isMainInput).firstOrNull ?? detail.fields.firstOrNull;

  /// Every value the order would carry, in full and in the service's order.
  List<({String label, String value})> get reviewValues => [
    for (final field in detail.fields)
      if (field.sent(values[field.key] ?? '') case final value?) (label: field.label, value: value),
  ];

  /// What the checks in the app find, by box.
  Map<String, String> get problems => {
    if (rule.parse(quantityText) == null) quantityBox: rule.invalidText,
    for (final MapEntry(:key, :value) in checkOrderFields(detail.fields, values).entries)
      inputBox(key): issueText(value.code, line: value.line),
    if (takesFile && detail.fields.isEmpty && fileId == null) fileBox: 'Attach the file this service needs.',
  };

  /// The first box, from the top of the form, that holds one of [messages].
  String? firstBox(Map<String, String> messages) => [
    quantityBox,
    for (final field in detail.fields) inputBox(field.key),
    fileBox,
  ].where(messages.containsKey).firstOrNull;

  /// The body of `POST /client/orders`. Its keys keep their order, so an unchanged form is the same body.
  Map<String, Object?> get body {
    final inputs = orderInputs(detail.fields, values);
    return {
      'serviceId': detail.service.id,
      if (rule.mode is! SingleQuantity) 'quantity': quantity,
      if (inputs.isNotEmpty) 'inputs': inputs,
      if (takesFile && fileId != null) 'fileId': fileId,
    };
  }

  /// Whether [other] holds the same order as entered, whatever the service looked like each time.
  bool entersSame(OrderDraft other) =>
      quantity == other.quantity &&
      fileId == other.fileId &&
      const DeepCollectionEquality().equals(values, other.values);

  /// The same entries for the service as it was read again. A quantity that a changed rule no longer sells becomes the
  /// new default.
  OrderDraft reread(MerchantServiceDetail now) {
    final next = now.service.quantity;
    final keeps = next == rule || next.parse(quantityText) != null;
    return copyWith(detail: now, quantityText: keeps ? quantityText : '${next.defaultQuantity}');
  }
}
