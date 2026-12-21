import 'package:imei_hub/core/json/json.dart';

/// The kinds of services the shop sells, in the order it lists them.
enum ServiceType implements WireEnum {
  imei('imei'),
  server('server'),
  rent('rent'),
  file('file'),
  remote('remote'),
  unknown('');

  const ServiceType(this.wire);

  @override
  final String wire;
}
