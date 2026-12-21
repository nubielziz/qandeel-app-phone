import 'package:imei_hub/core/json/json.dart';

/// The kinds of services the shop sells.
enum ServiceType implements WireEnum {
  imei('imei'),
  server('server'),
  remote('remote'),
  file('file'),
  rent('rent'),
  unknown('');

  const ServiceType(this.wire);

  @override
  final String wire;
}
