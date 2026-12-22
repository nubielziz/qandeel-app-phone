import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../support/contract.dart';
import '../support/live.dart';

/// The box with this name over it.
Finder box(String label) => find.byWidgetPredicate((widget) => widget is AppField && widget.label == label);

bool hasFocus(LiveScreen screen, String label) => screen.tester
    .state<EditableTextState>(find.descendant(of: box(label), matching: find.byType(EditableText)))
    .widget
    .focusNode
    .hasFocus;

String textOf(LiveScreen screen, String label) => screen.tester
    .widget<EditableText>(find.descendant(of: box(label), matching: find.byType(EditableText)))
    .controller
    .text;

/// The shop sells to these countries.
void sellsTo(LiveScreen screen, List<String> countries) {
  final config = contractRoute('GET', '/store/v1/config').example! as Map<String, dynamic>;
  final rate = (config['taxRates'] as List).first as Map<String, dynamic>;
  config['taxRates'] = [
    for (final country in countries) {...rate, 'country': country},
  ];
  screen.api.reply('GET', '/store/v1/config', config);
}

/// A visitor whose sign-in still asks for [step].
Future<void> waitFor(LiveScreen screen, SignInStep step) async {
  await screen.tester.runAsync(() => screen.container.read(sessionControllerProvider.notifier).restore());
  screen.container.read(sessionControllerProvider.notifier).pending(step);
}

SessionState sessionOf(LiveScreen screen) => screen.container.read(sessionControllerProvider);
