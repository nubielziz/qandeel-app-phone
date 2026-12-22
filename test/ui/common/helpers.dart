import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:material_ui/material_ui.dart';

/// Some shared parts under each other, as on a page of the app.
Widget partsPage(List<Widget> parts, {double gap = 14}) => AppPage(
  child: SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(AppPage.side),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: gap, children: parts),
    ),
  ),
);

/// A part whose value the test changes from outside.
Widget changing<T>(ValueNotifier<T> value, Widget Function(T value) build) =>
    ValueListenableBuilder(valueListenable: value, builder: (_, now, _) => build(now));

/// A page with one button that runs [action], such as opening a sheet.
Widget openerPage(void Function(BuildContext context) action) => AppPage(
  child: Center(
    child: Builder(
      builder: (context) => GestureDetector(
        onTap: () => action(context),
        child: const SizedBox(width: 200, height: 60, child: Text('Open')),
      ),
    ),
  ),
);

String _wordsOf(SemanticsNode node) {
  final data = node.getSemanticsData();
  return [data.label, data.value].where((words) => words.isNotEmpty).join(': ').replaceAll('\n', ', ');
}

/// What TalkBack reads, one entry for every stop.
List<String> spoken(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal()) _wordsOf(node),
];

/// The touches the phone answers with, a refusal among them.
List<Object?> recordHaptics(WidgetTester tester) {
  final calls = <Object?>[];
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments);
      return null;
    });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return calls;
}

/// Puts [text] into the clipboard of the test; null empties it.
void fillClipboard(WidgetTester tester, String? text) {
  final messenger = tester.binding.defaultBinaryMessenger
    ..setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' && text != null ? {'text': text} : null,
    );
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
}

/// The touch of a refusal.
const refused = 'HapticFeedbackType.errorNotification';
