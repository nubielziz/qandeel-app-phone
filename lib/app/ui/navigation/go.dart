import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// An order that was just placed: enough to show it before it is read. A merchant's order has an [id], a customer's a [token].
@immutable
final class PlacedOrder {
  const PlacedOrder.merchant(int this.id, {required this.service, required this.type, this.art}) : token = null;
  const PlacedOrder.customer(String this.token, {required this.service, required this.type, this.art}) : id = null;

  final int? id;

  /// Opens the order without an account, so it is a password: never shown, only passed on.
  final String? token;

  /// The name of the service.
  final String service;
  final ServiceType type;

  /// The picture of the service, where it is known.
  final ServiceArt? art;
}

/// Leads from any screen to any other one. A feature never builds the screen of another feature: it asks here.
abstract interface class AppRoutes {
  /// Opens the page of [destination]: a tab, a page over it, or the browser for a page the app does not have. A page that needs an
  /// account leads to the sign-in first and is opened afterwards. With [replace] the page on top leaves for it.
  void to(AppDestination destination, {bool replace = false});

  /// Opens the page of a service that is already on screen, so its name and picture are there at once.
  void service(Service service, {String? imei, Object? heroTag});

  /// Starts an order of a service: the checkout for a customer, the order form for a merchant. [imei] and [quantity] fill its boxes.
  void order(Service service, {String? imei, int? quantity});

  /// Opens a merchant's order form where only the id of the service is known, such as "Order again".
  void orderAgain(int serviceId, {String? imei, int? quantity});

  /// Shows that an order was placed, in place of the pages that led to it. [from] is where its Pay button was.
  void placed(PlacedOrder order, {Rect? from});

  /// Opens the search, with [text] already typed.
  void search({String text = ''});

  /// Opens the camera to find the services for a phone.
  void scan();

  /// Opens the camera for a box of a form. Answers the IMEI, or null when it was closed.
  Future<String?> scanImei();
}

/// Puts the [AppRoutes] over every page.
class Go extends InheritedWidget {
  const Go({required this.routes, required super.child, super.key});

  final AppRoutes routes;

  static AppRoutes of(BuildContext context) => context.getInheritedWidgetOfExactType<Go>()!.routes;

  @override
  bool updateShouldNotify(Go old) => false;
}
