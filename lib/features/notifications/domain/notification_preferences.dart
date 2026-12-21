import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/field_issue.dart';

part 'notification_preferences.freezed.dart';

/// What a merchant is told by email.
@freezed
abstract class NotificationPreferences with _$NotificationPreferences {
  const factory NotificationPreferences({
    /// The account's address, which cannot be changed here.
    required String emailAddress,

    /// The available balance under which a warning is sent; null is off.
    required Money? lowBalanceThreshold,
    required List<PreferenceEvent> events,
  }) = _NotificationPreferences;
}

/// One event with its email switch.
@freezed
abstract class PreferenceEvent with _$PreferenceEvent {
  const factory PreferenceEvent({required String event, required String label, required bool email}) = _PreferenceEvent;
}

/// What a save sends: only what differs from what the API showed.
final class PreferencesChange {
  const PreferencesChange({required this.changesThreshold, required this.lowBalanceThreshold, required this.events});

  final bool changesThreshold;

  /// The new threshold when it [changesThreshold]; null removes it.
  final Money? lowBalanceThreshold;

  /// The changed switches, in the order of the list.
  final List<({String event, bool email})> events;

  bool get isEmpty => !changesThreshold && events.isEmpty;
}

/// The difference between what is [shown] and what the person chose: the [threshold] and the switches of [email] by event
/// name. An event without an entry is unchanged.
PreferencesChange preferencesChange(
  NotificationPreferences shown, {
  required Money? threshold,
  required Map<String, bool> email,
}) => PreferencesChange(
  changesThreshold: threshold != shown.lowBalanceThreshold,
  lowBalanceThreshold: threshold,
  events: [
    for (final event in shown.events)
      if (email[event.event] case final chosen? when chosen != event.email) (event: event.event, email: chosen),
  ],
);

final _amountShape = RegExp(r'^\d{1,12}(\.\d{1,4})?$');

/// An Arabic keyboard types its own digits and decimal mark.
String _latin(String typed) => latinDigits(typed.trim()).replaceAll('\u066B', '.');

/// The typed threshold: empty (off) or an amount of at least zero with at most four decimals, else `amount_shape`.
FieldIssue? checkThreshold(String typed) {
  final amount = _latin(typed);
  return amount.isEmpty || _amountShape.hasMatch(amount) ? null : const FieldIssue('amount_shape');
}

/// The amount of a threshold that passed [checkThreshold]; null when it is empty.
Money? thresholdOf(String typed) => Money.tryParse(_latin(typed), accountCurrency);

final _sentEvent = RegExp(r'^events\.(\d+)\.');

/// The refusals of a save by event name: the API numbers them by their place among the events that were [sent].
Map<String, FieldFailure> failuresByEvent(Failure? failure, List<String> sent) {
  final byEvent = <String, FieldFailure>{};
  if (failure is! ApiFailure) return byEvent;
  for (final field in failure.fields) {
    final place = int.tryParse(_sentEvent.firstMatch(field.field)?.group(1) ?? '');
    if (place != null && place < sent.length) byEvent.putIfAbsent(sent[place], () => field);
  }
  return byEvent;
}
