import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:material_ui/material_ui.dart';

/// Light, dark or as the phone: the person's choice, kept on the phone.
final class ThemeChoice extends Notifier<ThemeMode> {
  static const _key = 'theme';

  /// A choice made while the stored one is still being read wins.
  bool _chosen = false;

  @override
  ThemeMode build() {
    _chosen = false;
    unawaited(_restore(ref));
    return ThemeMode.system;
  }

  Future<void> _restore(Ref ref) async {
    final stored = await ref.read(jsonStoreProvider).read(_key);
    if (!ref.mounted || _chosen) return;
    state = ThemeMode.values.asNameMap()[stored] ?? ThemeMode.system;
  }

  void choose(ThemeMode mode) {
    _chosen = true;
    state = mode;
    unawaited(ref.read(jsonStoreProvider).write(_key, mode.name));
  }
}

final themeChoiceProvider = NotifierProvider<ThemeChoice, ThemeMode>(ThemeChoice.new);
