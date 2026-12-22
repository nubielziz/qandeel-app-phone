import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:meta/meta.dart';

/// The service a checkout is opened for, with the quantity wished.
typedef CheckoutStart = ({String slug, int? quantity});

/// Why a service cannot be bought through this checkout: it is not sold any more, or the team handles it.
enum CheckoutClosedReason { gone, file }

/// The step that opens a checkout.
@immutable
sealed class CheckoutFormState {
  const CheckoutFormState();
}

final class FormLoading extends CheckoutFormState {
  const FormLoading();
}

final class FormUnavailable extends CheckoutFormState {
  const FormUnavailable(this.failure);

  final Failure failure;
}

final class FormSignIn extends CheckoutFormState {
  const FormSignIn();
}

/// A merchant: the account's own order form for this service takes over.
final class FormMerchant extends CheckoutFormState {
  const FormMerchant(this.serviceId);

  final int serviceId;
}

final class FormClosed extends CheckoutFormState {
  const FormClosed(this.reason);

  final CheckoutClosedReason reason;
}

/// The checkout is open: go on with [token].
final class FormOpened extends CheckoutFormState {
  const FormOpened(this.token);

  final String token;
}

final class FormReady extends CheckoutFormState {
  const FormReady({
    required this.service,
    required this.email,
    required this.emailLocked,
    required this.asksCountry,
    required this.country,
    required this.regions,
    required this.region,
    required this.inputs,
    required this.quantity,
    required this.quantityChanged,
    required this.currency,
    required this.pricing,
    required this.sending,
    required this.errors,
    required this.problem,
  });

  /// The service as the API has it now, with its price in [currency] for the chosen country.
  final ServiceDetail service;
  final String email;

  /// An account buys with its own email.
  final bool emailLocked;
  final bool asksCountry;

  /// Empty while none is chosen.
  final String country;

  /// The regions of [country] with a tax of their own; empty asks for none.
  final List<String> regions;
  final String region;

  /// What was typed, by field key.
  final Map<String, String> inputs;

  /// As typed.
  final String quantity;

  /// The quantity was replaced because the service sells other quantities now.
  final bool quantityChanged;
  final String currency;

  /// A new price is on the way.
  final bool pricing;
  final bool sending;

  /// One sentence per field path (`email`, `country`, `region`, `quantity`, `inputs.<key>`).
  final Map<String, String> errors;
  final CheckoutProblem? problem;

  /// Whether there is a quantity to choose.
  bool get asksQuantity => service.quantity.mode is RangeQuantity || service.quantity.mode is PackQuantity;

  /// The quantity the totals are for.
  int get orderedQuantity => service.quantity.parse(quantity) ?? service.quantity.defaultQuantity;

  /// Tax counts once the country is known.
  bool get isTaxKnown => country.isNotEmpty;

  // Estimates only: the amounts are locked by the checkout itself, which rounds the tax once, on the whole net amount.
  Money get estimatedNet => service.service.price.net * orderedQuantity;
  Money get estimatedTax =>
      orderedQuantity == 1 ? service.service.price.tax : estimatedNet.percent(service.service.price.taxRate).toCents();
  Money get estimatedTotal => isTaxKnown ? estimatedNet + estimatedTax : estimatedNet;
}
