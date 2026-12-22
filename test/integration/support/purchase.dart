import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_controller.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/retail_order.dart';

import 'real_app.dart';

/// An IMEI service that takes one IMEI and is delivered by the team.
const imeiService = 'icloud-clean-lost-check';

const testImei = '490154203237518';

/// Fills in the checkout form of [slug] and opens the checkout. Gives its token.
Future<String> openCheckout(
  RealApp app, {
  String slug = imeiService,
  int? quantity,
  String country = 'DE',
  String? email,
}) async {
  final provider = checkoutFormProvider((slug: slug, quantity: quantity));
  final form = app.hold(provider, provider.notifier);
  final ready = await app.waitFor(provider, (state) => state is! FormLoading) as FormReady;
  if (email != null) form.setEmail(email);
  if (ready.asksCountry) form.setCountry(country);
  for (final field in ready.service.fields) {
    if (field.type == OrderFieldType.imei) form.setInput(field.key, testImei);
  }
  await form.submit();
  final state = app.container.read(provider);
  if (state is FormReady) fail('No checkout: ${state.errors} ${state.problem?.message}');
  return (state as FormOpened).token;
}

/// Ticks everything the open checkout of [token] requires.
Future<OpenCheckoutController> acceptAll(RealApp app, String token) async {
  final provider = openCheckoutProvider(token);
  final checkout = app.hold(provider, provider.notifier);
  final open = await app.waitFor(provider, (state) => state is CheckoutOpen) as CheckoutOpen;
  for (final purpose in open.checkout.consent.missing) {
    checkout.accept(purpose, true);
  }
  return checkout;
}

/// Buys [slug] from the balance of the signed-in customer, as a person does it in the app, and gives the order.
Future<RetailOrder> buyFromBalance(RealApp app, {String slug = imeiService}) async {
  final token = await openCheckout(app, slug: slug);
  await (await acceptAll(app, token)).pay();
  final paid = app.container.read(openCheckoutProvider(token));
  if (paid is CheckoutOpen) fail('Not paid: ${paid.problem?.message}');
  final order = (paid as CheckoutPaid).checkout.trackingToken;
  final list = await app.waitFor(
    retailOrdersProvider,
    (list) => list.value?.items.any((row) => row.trackingToken == order) ?? false,
  );
  return list.requireValue.items.firstWhere((row) => row.trackingToken == order);
}
