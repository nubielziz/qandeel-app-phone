import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/domain/notification_preferences.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// What a merchant is told by email. Other accounts have no such settings and send nothing.
final class NotificationPreferencesController extends RefreshableNotifier<NotificationPreferences> {
  @override
  Read<NotificationPreferences> source() {
    ref.watchFamily(AccountFamily.client);
    final repository = ref.watch(notificationsRepositoryProvider);
    return (cancellation) => repository.preferences(cancellation: cancellation);
  }

  /// Shows what a save answered.
  void saved(NotificationPreferences preferences) => show(preferences);
}

final notificationPreferencesProvider =
    NotifierProvider.autoDispose<NotificationPreferencesController, AsyncValue<NotificationPreferences>>(
      NotificationPreferencesController.new,
    );

/// Saves the preferences. The result is what the API keeps now.
final class SaveNotificationPreferencesController extends AccountActionNotifier<NotificationPreferences> {
  /// The events of the last request, which the API's refusals are numbered by.
  List<String> _sent = const [];

  @override
  ActionState<NotificationPreferences> build() {
    _sent = const [];
    return super.build();
  }

  /// Why the last save refused an event, by event name.
  Map<String, FieldFailure> get eventFailures => failuresByEvent(state.failure, _sent);

  /// Sends what differs from the preferences on screen: the typed [threshold] and the [email] switches by event name. With
  /// no difference nothing is sent. A threshold that is no amount fails on `lowBalanceThreshold`.
  Future<void> save({required String threshold, required Map<String, bool> email}) async {
    if (state.isRunning) return;
    final ref = this.ref;
    final shown = ref.read(notificationPreferencesProvider).value;
    if (shown == null) return;
    final issue = checkThreshold(threshold);
    final change = preferencesChange(shown, threshold: thresholdOf(threshold), email: email);
    if (issue == null && change.isEmpty) return;
    final repository = ref.read(notificationsRepositoryProvider);
    await perform(() async {
      if (issue != null) throw ValidationFailure([FieldFailure(field: 'lowBalanceThreshold', code: issue.code)]);
      _sent = [for (final (:event, email: _) in change.events) event];
      final NotificationPreferences saved;
      try {
        saved = await repository.savePreferences(change);
      } on Failure catch (failure) {
        if (!failure.isOutcomeUnknown || isOver(ref)) rethrow;
        // Nobody knows whether they were saved: the API tells what it keeps now.
        final unread = await ref.read(notificationPreferencesProvider.notifier).refresh();
        final now = isOver(ref) ? null : ref.read(notificationPreferencesProvider).value;
        if (unread != null || now == null) rethrow;
        if (!preferencesChange(now, threshold: thresholdOf(threshold), email: email).isEmpty) rethrow;
        return now;
      }
      // Never into the preferences of the next account.
      if (!isOver(ref)) ref.read(notificationPreferencesProvider.notifier).saved(saved);
      return saved;
    });
  }
}

final saveNotificationPreferencesProvider =
    NotifierProvider.autoDispose<SaveNotificationPreferencesController, ActionState<NotificationPreferences>>(
      SaveNotificationPreferencesController.new,
    );
