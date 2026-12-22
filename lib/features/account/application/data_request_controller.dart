import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/account_providers.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// Asking for a copy of the account's data, or for its erasure. The answer is the request the team now has.
final class DataRequestController extends AccountActionNotifier<DataRequest> {
  Future<void> requestExport() => perform(() => accountCall(ref).$2.requestDataExport());

  /// Nothing happens for an account that cannot ask: a merchant rank is moved by the team first.
  Future<void> requestErasure() async {
    if (!(ref.read(accountProvider)?.canRequestErasure ?? false)) return;
    await perform(() => accountCall(ref).$2.requestErasure());
  }
}

/// One for each kind of request: the answer to one stays while the other is asked for.
final dataRequestProvider = NotifierProvider.autoDispose
    .family<DataRequestController, ActionState<DataRequest>, DataRequestKind>((_) => DataRequestController());
