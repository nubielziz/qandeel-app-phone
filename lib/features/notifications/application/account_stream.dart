import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/live/live_lifecycle.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The live stream of the signed-in account, or null while nobody is signed in: one for the whole app, because the API allows
/// three for a session. It carries the notifications and what happens in the account's tickets.
///
/// A new connection starts when the account changes, so listen to its events in a `build` that watches this provider.
final accountStreamProvider = Provider<LiveConnection?>((ref) {
  final scope = ref.watch(accountScopeOrNullProvider);
  if (scope == null) return null;
  final api = ref.watch(apiClientProvider);
  final path = switch (scope.family) {
    AccountFamily.store => '/store/v1/me/stream',
    AccountFamily.client => '/client/stream',
  };
  final connection = LiveConnection(
    open: (cursor, cancellation) => api.events(path, query: {'cursor': cursor}, cancellation: cancellation),
    clock: ref.watch(clockProvider),
    keyOf: _keyOf,
  );
  ref.runLive(connection);
  return connection;
});

/// After a reconnect the API may repeat what was already delivered: a new item and a new message are the only events that must
/// not count twice.
String? _keyOf(LiveStreamEvent event) => switch ((event.name, event.data)) {
  ('notification.created', {'item': {'id': final Object id}}) => 'item:$id',
  ('ticket.message.created', {'message': {'id': final Object id}}) => 'message:$id',
  _ => null,
};
