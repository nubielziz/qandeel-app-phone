import 'package:imei_hub/core/json/json.dart';

/// Where an order stands.
enum OrderStatus implements WireEnum {
  pending('pending'),
  processing('processing'),
  completed('completed'),
  rejected('rejected'),
  unknown('');

  const OrderStatus(this.wire);

  @override
  final String wire;

  /// The order can still change by itself.
  bool get isOpen => this != completed && this != rejected;
}
