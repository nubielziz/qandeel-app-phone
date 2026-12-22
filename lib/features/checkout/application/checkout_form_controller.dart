import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/core/validation/person_checks.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/domain/checkout_access.dart';
import 'package:imei_hub/features/checkout/domain/placed_errors.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

/// The codes of a refused quantity: the rule of the service may have changed.
const _quantityCodes = {'invalid_quantity', 'too_small', 'too_big', 'invalid_type'};

/// Takes what a buyer types for one service and opens a checkout with it.
final class CheckoutFormController extends Notifier<CheckoutFormState> with BuildLife<CheckoutFormState> {
  CheckoutFormController(this.start);

  final CheckoutStart start;

  // What was typed outlives a rebuild, so that signing in loses nothing.
  String _email = '';
  String _country = '';
  String _region = '';
  final Map<String, String> _inputs = {};
  String? _quantity;
  bool _checked = false;

  /// The account that typed it, or null for a guest.
  int? _typedBy;

  late int? _accountId;
  AccessAccount? _account;
  ShopConfig? _config;
  ServiceDetail? _service;

  /// The service of the checkout this form has opened.
  ServiceDetail? _ordered;
  String _currency = '';
  RequestCancellation? _reading;
  Map<String, String> _errors = {};
  CheckoutProblem? _problem;
  bool _quantityChanged = false;
  bool _pricing = false;
  bool _sending = false;

  @override
  CheckoutFormState build() {
    final buyer = ref.watch(checkoutBuyerProvider);
    _account = null;
    _config = null;
    _service = null;
    _ordered = null;
    _reading = null;
    _errors = {};
    _problem = null;
    _quantityChanged = false;
    _pricing = false;
    _sending = false;
    ref.onDispose(() => _reading?.cancel());
    ref.listen(currencyProvider, (_, next) {
      final code = next.value?.code;
      if (code != null && code != _currency && _service != null) unawaited(_reprice(ref));
    });
    if (buyer == null) {
      return switch (ref.watch(sessionControllerProvider)) {
        SessionUnreachable(:final failure) => FormUnavailable(failure),
        _ => const FormLoading(),
      };
    }
    _accountId = buyer.accountId;
    if (_accountId != null) {
      final built = ref;
      // The email and the country may have changed elsewhere since they were read; the tax follows the country.
      unawaited(ref.read(sessionControllerProvider.notifier).reloadAccount());
      ref.listen(accountProvider, (_, account) {
        if (account != null && account.id == _accountId) _takeProfile(built);
      });
    }
    if (_accountId != _typedBy && _typedBy != null) {
      // An expired session keeps the values for the same account; another account or a sign-out does not.
      final session = ref.read(sessionControllerProvider);
      if (_accountId != null || (session is SignedOut && session.endedBy == null)) _forgetTyped();
    }
    if (_accountId != null) _typedBy = _accountId;
    unawaited(_load(ref));
    return const FormLoading();
  }

  void retry() {
    if (ref.read(sessionControllerProvider) is SessionUnreachable) {
      unawaited(ref.read(sessionControllerProvider.notifier).restore());
    } else {
      // Settings that failed to load are asked for again.
      if (ref.read(shopConfigProvider).hasError) ref.invalidate(shopConfigProvider);
      ref.invalidateSelf();
    }
  }

  /// Takes the form up again once the checkout it opened was left: with everything that was typed, and with the fields and the price
  /// of today.
  void takeUpAgain() {
    // Another account or a new session has built the form again already.
    if (state is! FormOpened) return;
    _service = _ordered;
    _sending = false;
    _emit();
    unawaited(_reprice(ref));
  }

  void setEmail(String email) {
    if (_account != null) return;
    _email = email;
    _typed('email');
  }

  void setCountry(String country) {
    if (_account?.country != null) return;
    _country = country;
    _region = '';
    _errors.remove('region');
    _typed('country');
    unawaited(_reprice(ref));
  }

  void setRegion(String region) {
    _region = region;
    _typed('region');
    unawaited(_reprice(ref));
  }

  void setInput(String key, String value) {
    _inputs[key] = value;
    _typed('inputs.$key');
  }

  void setQuantity(String quantity) {
    _quantity = quantity;
    _quantityChanged = false;
    _typed('quantity');
  }

  Future<void> submit() async {
    if (state is! FormReady || _sending) return;
    final ref = this.ref;
    final service = _service!;
    _checked = true;
    _errors = _localErrors(service);
    _problem = null;
    if (_errors.isNotEmpty) return _emit();
    _sending = true;
    _emit();
    // What passed the check is what is sent: the boxes stay open while the request is on its way.
    final email = _email.trim();
    final country = _country;
    var region = _regions().contains(_region) ? _region : null;
    final currency = _currency;
    final quantity = service.quantity.parse(_quantity!)!;
    final inputs = orderInputs(service.fields, _inputs);
    try {
      final humanToken = await ref.read(humanCheckProvider).token();
      if (isOver(ref)) return;
      // An account's email and country have no box, so what its profile says now is sent.
      final account = _account;
      if (account?.country != null) region = _regions().contains(_region) ? _region : null;
      final checkout = await ref
          .read(checkoutRepositoryProvider)
          .create(
            serviceId: service.service.id,
            email: account?.email ?? email,
            country: account?.country ?? country,
            region: region,
            currency: currency,
            quantity: quantity,
            inputs: inputs,
            humanToken: humanToken,
          );
      if (isOver(ref)) return;
      unawaited(
        ref
            .read(unfinishedCheckoutProvider.notifier)
            .keep(
              UnfinishedCheckout(
                token: checkout.token,
                slug: start.slug,
                quantity: checkout.quantity,
                ownerId: _accountId,
              ),
            ),
      );
      _ordered = _service;
      _end(FormOpened(checkout.token));
    } on Failure catch (failure) {
      // A form that was closed meanwhile has nothing left to say the refusal on.
      if (!isOver(ref) && state is FormReady) await _refused(ref, failure);
    }
  }

  Future<void> _refused(Ref ref, Failure failure) async {
    final service = _service!;
    if (failure.code == ApiCodes.rankNotAllowed) {
      _end(FormMerchant(service.service.id));
      // The new rank rebuilds this controller.
      await ref.read(sessionControllerProvider.notifier).reloadAccount();
      return;
    }
    final reference = failureReference(failure);
    if (failure case ApiFailure(isUnauthorized: true)) {
      if (_accountId != null) {
        // An ended session rebuilds this controller, which keeps what was typed.
        await ref.read(sessionControllerProvider.notifier).reloadAccount();
        if (isOver(ref)) return;
      }
      _problem = CheckoutProblem(
        _accountId == null ? 'Guest checkout is turned off. Sign in to continue.' : failureText(failure),
        wayOut: CheckoutWayOut.signIn,
      );
    } else if (failure.code == ApiCodes.accountSuspended) {
      _problem = CheckoutProblem(
        'We cannot open a checkout with these details. If you think this is a mistake, contact support.',
        reference: reference,
        wayOut: CheckoutWayOut.support,
      );
    } else if (failure.code == ApiCodes.maintenance) {
      _problem = CheckoutProblem(
        withMaintenanceEnd('Checkout is temporarily unavailable because of maintenance. Try again soon.', failure),
        reference: reference,
      );
    } else {
      await _place(ref, failure);
      if (isOver(ref)) return;
    }
    _sending = false;
    if (state is FormReady) _emit();
  }

  /// Puts each field error under its box; whatever has none becomes the message of the form.
  Future<void> _place(Ref ref, Failure failure) async {
    final reference = failureReference(failure);
    final shown = _service!;
    final mainInput = shown.fields.where((field) => field.isMainInput).firstOrNull;
    final mainPath = mainInput == null ? null : 'inputs.${mainInput.key}';
    var errors = failure is ApiFailure ? failure.fields : const <FieldFailure>[];
    if (failure.code == ApiCodes.invalidImei && mainPath != null) {
      errors = [
        for (final error in errors)
          error.field == 'imei' ? FieldFailure(field: mainPath, code: error.code, message: error.message) : error,
        if (errors.isEmpty) FieldFailure(field: mainPath, code: ApiCodes.invalidImei),
      ];
    }
    final refusesQuantity = errors.any((error) => error.field == 'quantity' && _quantityCodes.contains(error.code));
    // Staff may have changed the fields or the quantities since they were read: the refusal speaks of those of today.
    if (refusesQuantity || errors.any((error) => error.field.startsWith('inputs.'))) {
      await _reprice(ref, refused: refusesQuantity);
      if (isOver(ref) || state is! FormReady) return;
    }
    final service = _service!;
    final placed = placeFieldErrors(
      errors,
      drawnPaths(
        fieldKeys: service.fields.map((field) => field.key),
        email: _account == null,
        country: _account?.country == null,
        region: _regions().isNotEmpty,
        quantity: service.quantity.mode is RangeQuantity || service.quantity.mode is PackQuantity,
      ),
    );
    _errors = {for (final MapEntry(:key, :value) in placed.fields.entries) key: fieldText(value)};
    if (placed.service case final refused?) {
      _problem = CheckoutProblem(
        refused.code == 'not_available' || refused.code == 'not_orderable'
            ? fieldText(refused)
            : 'This service cannot be ordered right now.',
        reference: reference,
        wayOut: CheckoutWayOut.support,
      );
    } else if (_dropped(errors, from: shown, now: service) case final dropped when dropped.isNotEmpty) {
      _problem = CheckoutProblem(
        'This service no longer asks for: ${dropped.join(', ')}. Check the form, then continue.',
      );
    } else if (placed.unplaced case final refused?) {
      _problem = _unboxed(refused, reference);
    } else if (_errors.isEmpty) {
      _problem = CheckoutProblem(failureText(failure), reference: reference);
    }

    if (!refusesQuantity) return;
    final text = service.quantity.invalidText;
    if (service.quantity.mode is RangeQuantity || service.quantity.mode is PackQuantity) {
      _errors['quantity'] = text;
    } else {
      _errors.remove('quantity');
      _problem = CheckoutProblem(text, reference: reference);
    }
  }

  /// The names of the boxes that were filled in and refused because the service has them no more.
  static List<String> _dropped(List<FieldFailure> errors, {required ServiceDetail from, required ServiceDetail now}) {
    final kept = {for (final field in now.fields) field.key};
    final refused = {for (final error in errors) error.field};
    return [
      for (final field in from.fields)
        if (!kept.contains(field.key) && refused.contains('inputs.${field.key}')) field.label,
    ];
  }

  /// The message of the form for a refused value it has no box for, so it has to name the value.
  CheckoutProblem _unboxed(FieldFailure refused, String? reference) => CheckoutProblem(
    switch ((refused.field, refused.code)) {
      ('email', 'blocked') => 'Your email is blocked. Contact support.',
      ('country', 'unsupported') => issueText('country_unsupported'),
      ('currency', 'not_offered') => 'This currency is not offered. Choose another one.',
      _ => fieldText(refused),
    },
    reference: reference,
    wayOut: refused.code == 'blocked' ? CheckoutWayOut.support : null,
  );

  Future<void> _load(Ref ref) async {
    try {
      final config = await ref.read(shopConfigProvider.future);
      if (isOver(ref)) return;
      final currency = await ref.read(currencyProvider.future);
      if (isOver(ref)) return;
      _config = config;
      _currency = currency.code;
      final access = checkoutAccess(
        ref.read(sessionControllerProvider),
        guestCheckout: ref.read(environmentProvider).guestCheckout && config.guestCheckout,
      );
      _account = access is AccessAccount ? access : null;
      // What an account typed is never shown to a guest.
      if (access is AccessGuest && _typedBy != null) _forgetTyped();
      final cancellation = _reading = RequestCancellation();
      final country = _chosenCountry;
      final service = await _read(ref, cancellation);
      if (isOver(ref) || cancellation.isCancelled) return;
      if (access is AccessMerchant) {
        state = FormMerchant(service.service.id);
      } else if (service.service.type == ServiceType.file) {
        state = const FormClosed(CheckoutClosedReason.file);
      } else if (access is AccessNeedsSignIn) {
        state = const FormSignIn();
      } else {
        _service = service;
        _firstQuantity(service.quantity);
        _emit();
        // The currency or the profile's country may have changed while the service was being read.
        if (ref.read(currencyProvider).value?.code != _currency || _chosenCountry != country) await _reprice(ref);
      }
    } on Failure catch (failure) {
      if (isOver(ref) || failure is CancelledFailure) return;
      state = failure.code == ApiCodes.notFound
          ? const FormClosed(CheckoutClosedReason.gone)
          : FormUnavailable(failure);
    }
  }

  /// Takes over the email and the country of the account that types, when its profile says other ones now.
  void _takeProfile(Ref ref) {
    final old = _account;
    // Before the form is loaded, the profile is read by the load itself.
    if (old == null || isOver(ref)) return;
    final access = checkoutAccess(ref.read(sessionControllerProvider), guestCheckout: false);
    if (access is! AccessAccount || (access.email == old.email && access.country == old.country)) return;
    _account = access;
    // A refusal of the old email or country says nothing of the new one.
    _problem = null;
    if (access.country == old.country) return _emit();
    _region = '';
    _errors
      ..remove('country')
      ..remove('region');
    _emit();
    unawaited(_reprice(ref));
  }

  Future<ServiceDetail> _read(Ref ref, RequestCancellation cancellation) {
    final country = _chosenCountry;
    final region = _regions().contains(_region) ? _region : null;
    return ref
        .read(catalogRepositoryProvider)
        .service(
          start.slug,
          currency: _currency,
          buyerCountry: country.isEmpty ? null : country,
          region: region,
          cancellation: cancellation,
        );
  }

  /// Reads the service again for today's currency, country and region. A newer read drops this one; a failed one keeps what
  /// is shown. [refused] says the API has just refused the quantity.
  Future<void> _reprice(Ref ref, {bool refused = false}) async {
    if (_service == null) return;
    _reading?.cancel();
    final cancellation = _reading = RequestCancellation();
    _currency = ref.read(currencyProvider).value?.code ?? _currency;
    _pricing = true;
    _emit();
    try {
      final service = await _read(ref, cancellation);
      if (isOver(ref) || cancellation.isCancelled) return;
      _pricing = false;
      if (service.service.type == ServiceType.file) return _end(const FormClosed(CheckoutClosedReason.file));
      _applyRule(service.quantity, refused: refused);
      _service = service;
      _emit();
    } on Failure catch (failure) {
      if (isOver(ref) || cancellation.isCancelled) return;
      _pricing = false;
      if (failure.code == ApiCodes.notFound) {
        _end(const FormClosed(CheckoutClosedReason.gone));
      } else {
        _emit();
      }
    }
  }

  void _firstQuantity(QuantityRule rule) {
    if (_quantity == null) {
      final (:quantity, :changed) = rule.coerce(start.quantity);
      _quantity = '$quantity';
      _quantityChanged = changed;
    } else {
      _keepQuantity(rule, refused: false);
    }
  }

  void _applyRule(QuantityRule next, {required bool refused}) {
    if (next != _service!.quantity) _keepQuantity(next, refused: refused);
  }

  /// A quantity [rule] accepts stays. Otherwise the default is taken, except after a refusal, where the buyer of packs
  /// chooses again and the typed number of a range stays to be corrected.
  void _keepQuantity(QuantityRule rule, {required bool refused}) {
    final typed = int.tryParse(latinDigits(_quantity!.trim()));
    if (typed != null && rule.allows(typed)) return;
    if (refused && rule.mode is PackQuantity) {
      _quantity = '';
    } else if (!refused || rule.mode is! RangeQuantity) {
      _quantity = '${rule.defaultQuantity}';
      _errors.remove('quantity');
      _quantityChanged = !refused && typed != null;
    }
  }

  String get _chosenCountry => _account?.country ?? _country;

  List<String> _regions() => [
    for (final rate in _config?.taxRates ?? const <TaxRate>[])
      if (rate.country == _chosenCountry && rate.region.isNotEmpty) rate.region,
  ];

  Map<String, String> _localErrors(ServiceDetail service) => {
    if (_account == null)
      if (checkEmail(_email) case final issue?) 'email': issueText(issue.code),
    if (_chosenCountry.isEmpty) 'country': issueText('required'),
    if (service.quantity.parse(_quantity!) == null) 'quantity': service.quantity.invalidText,
    for (final MapEntry(:key, :value) in checkOrderFields(service.fields, _inputs).entries)
      'inputs.$key': issueText(value.code, line: value.line),
  };

  /// A typed box loses its message; after the first "continue" it gets today's one.
  void _typed(String path) {
    final service = _service;
    if (service == null) return;
    _errors.remove(path);
    if (_checked) {
      if (_localErrors(service)[path] case final sentence?) _errors[path] = sentence;
    }
    _emit();
  }

  /// The form is over: a price that is still on the way must not bring it back.
  void _end(CheckoutFormState last) {
    _reading?.cancel();
    _service = null;
    state = last;
  }

  void _forgetTyped() {
    _email = '';
    _country = '';
    _region = '';
    _inputs.clear();
    _quantity = null;
    _checked = false;
    _typedBy = null;
  }

  void _emit() {
    final service = _service;
    if (service == null) return;
    state = FormReady(
      service: service,
      email: _account?.email ?? _email,
      emailLocked: _account != null,
      asksCountry: _account?.country == null,
      country: _chosenCountry,
      regions: _regions(),
      region: _region,
      inputs: Map.unmodifiable(_inputs),
      quantity: _quantity!,
      quantityChanged: _quantityChanged,
      currency: _currency,
      pricing: _pricing,
      sending: _sending,
      errors: Map.unmodifiable(_errors),
      problem: _problem,
    );
  }
}

final checkoutFormProvider = NotifierProvider.autoDispose
    .family<CheckoutFormController, CheckoutFormState, CheckoutStart>(CheckoutFormController.new);
