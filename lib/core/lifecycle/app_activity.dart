import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app is in front of the person. `bootstrap` feeds it from the system; streams stop and lists refresh by it.
final class AppActivity extends Notifier<bool> {
  @override
  bool build() => true;

  void report({required bool active}) => state = active;
}

final appActiveProvider = NotifierProvider<AppActivity, bool>(AppActivity.new);
