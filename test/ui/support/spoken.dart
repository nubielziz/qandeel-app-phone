import 'package:flutter_test/flutter_test.dart';

/// What a screen reader says without being asked: Android only hears of a live node that has words of its own, not of one whose
/// words stand in a node below it.
SemanticsFinder spoken(Pattern words) => find.semantics.byPredicate((node) {
  final data = node.getSemanticsData();
  return !node.isMergedIntoParent && data.flagsCollection.isLiveRegion && data.label.contains(words);
}, describeMatch: (_) => 'a live node that says "$words"');

/// The words a person hears one after the other who goes through the page with a screen reader.
List<String> readInOrder(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    if (node.getSemanticsData().label case final words when words.isNotEmpty) words,
];
