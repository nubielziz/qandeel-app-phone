import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/data/api_wallet_repository.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/domain/wallet_repository.dart';

final walletRepositoryProvider = Provider<WalletRepository>((ref) => ApiWalletRepository(ref.watch(apiClientProvider)));

/// The balance of the signed-in account. Call `refresh()` after an action that moved money: an order, a payment, a top-up.
final class WalletController extends RefreshableNotifier<Wallet> {
  @override
  Read<Wallet> source() {
    final family = ref.watchAccountScope().family;
    final repository = ref.watch(walletRepositoryProvider);
    ref.refreshOnLive({'wallet', 'payment', 'order', 'billing'}, () => unawaited(refresh()));
    return (cancellation) => repository.wallet(family, cancellation: cancellation);
  }
}

final walletProvider = NotifierProvider.autoDispose<WalletController, AsyncValue<Wallet>>(WalletController.new);
