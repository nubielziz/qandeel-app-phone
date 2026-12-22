import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';

/// What the person set for this phone alone. The shop knows nothing of it.
@immutable
final class PhoneSettings {
  const PhoneSettings({this.unlock = false, this.confirmPayments = false, this.hideBalance = false});

  /// The app opens only after a fingerprint or the screen lock.
  final bool unlock;

  /// The same before the wallet is charged.
  final bool confirmPayments;
  final bool hideBalance;

  PhoneSettings copyWith({bool? unlock, bool? confirmPayments, bool? hideBalance}) => PhoneSettings(
    unlock: unlock ?? this.unlock,
    confirmPayments: confirmPayments ?? this.confirmPayments,
    hideBalance: hideBalance ?? this.hideBalance,
  );
}

/// Null until the stored settings are read: nothing private may show before that.
final class PhoneSettingsController extends Notifier<PhoneSettings?> {
  static const _key = 'phone_settings';

  late Future<void> _restored;

  @override
  PhoneSettings? build() {
    _restored = _restore(ref);
    return null;
  }

  Future<void> _restore(Ref ref) async {
    final stored = await ref.read(jsonStoreProvider).read(_key);
    if (!ref.mounted) return;
    state = switch (stored) {
      final Map<String, Object?> values => PhoneSettings(
        unlock: values['unlock'] == true,
        confirmPayments: values['confirmPayments'] == true,
        hideBalance: values['hideBalance'] == true,
      ),
      _ => const PhoneSettings(),
    };
  }

  void change(PhoneSettings Function(PhoneSettings settings) edit) {
    final settings = state;
    if (settings == null) {
      // The other settings are not known yet, and must not be lost.
      final ref = this.ref;
      unawaited(_restored.then((_) => ref.mounted ? change(edit) : null));
      return;
    }
    final next = state = edit(settings);
    unawaited(
      ref.read(jsonStoreProvider).write(_key, {
        'unlock': next.unlock,
        'confirmPayments': next.confirmPayments,
        'hideBalance': next.hideBalance,
      }),
    );
  }
}

final phoneSettingsProvider = NotifierProvider<PhoneSettingsController, PhoneSettings?>(PhoneSettingsController.new);
