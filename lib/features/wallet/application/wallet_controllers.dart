import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/data/api_wallet_repository.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/domain/wallet_repository.dart';
import 'package:imei_hub/features/wallet/domain/wallet_rules.dart';

/// The live events after which money and its papers are read again.
const moneyEvents = {'wallet', 'payment', 'billing'};

final walletRepositoryProvider = Provider<WalletRepository>((ref) => ApiWalletRepository(ref.watch(apiClientProvider)));

/// The balance of the signed-in account. Call `refresh()` after an action that moved money: an order, a payment, a top-up.
final class WalletController extends RefreshableNotifier<Wallet> {
  @override
  Read<Wallet> source() {
    final family = ref.watchAccountScope().family;
    final repository = ref.watch(walletRepositoryProvider);
    ref.refreshOnLive({...moneyEvents, 'order'}, () => unawaited(refresh()));
    return (cancellation) => repository.wallet(family, cancellation: cancellation);
  }
}

final walletProvider = NotifierProvider.autoDispose<WalletController, AsyncValue<Wallet>>(WalletController.new);

/// What the store balance allows; null while it is not known, and for an account without one.
final walletCapabilitiesProvider = Provider.autoDispose<WalletCapabilities?>(
  (ref) => switch (ref.watch(walletProvider).value) {
    final RetailWallet wallet => walletCapabilities(wallet),
    _ => null,
  },
);

/// The balance of the home screen; null while it is being read, and while the app still looks for a stored session.
final homeBalanceProvider = Provider.autoDispose<HomeBalance?>((ref) {
  if (ref.watch(accountScopeOrNullProvider) == null) {
    return ref.watch(sessionControllerProvider) is SessionRestoring ? null : const HomeSignedOut();
  }
  return switch (ref.watch(walletProvider)) {
    AsyncData(:final value) => homeBalance(value),
    AsyncError() => const HomeNoWallet(),
    _ => null,
  };
});

/// The ways the signed-in account can pay money in: of a top-up, or of an invoice.
final class PaymentMethodsController extends RefreshableNotifier<List<PaymentMethod>> {
  @override
  Read<List<PaymentMethod>> source() {
    final family = ref.watchAccountScope().family;
    final repository = ref.watch(walletRepositoryProvider);
    return (cancellation) => repository.paymentMethods(family, cancellation: cancellation);
  }
}

final paymentMethodsProvider = NotifierProvider.autoDispose<PaymentMethodsController, AsyncValue<List<PaymentMethod>>>(
  PaymentMethodsController.new,
);
