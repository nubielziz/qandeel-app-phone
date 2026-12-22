import 'dart:async';
import 'dart:math';

/// Something on screen, as a screen reader gets it. The place is in the points [Hand.touch] takes.
typedef Node = ({String words, Rectangle<double> place, bool taps, bool writes, bool isNamed});

/// The app in somebody's hands: on an emulator, or in a widget test that keeps the words of the way in step with the screens.
abstract base class Hand {
  /// What is on screen now.
  Future<List<Node>> nodes();
  Future<void> touch(Point<double> place);
  Future<void> drag(Point<double> from, Point<double> to);

  /// Writes into the field that has the focus, instead of what is there.
  Future<void> write(String text);
  Future<void> hideKeyboard();
  Future<void> back();
  Future<void> look(Duration time);
  Future<void> shoot(String name);

  /// Ends the app and opens it again on the same phone.
  Future<void> restart();
  Point<double> get size;

  /// Waits until [words] are on screen, further down the page if need be, and fails with everything that is there instead.
  Future<Node> sees(String words, {Duration within = const Duration(seconds: 30)}) async {
    final watch = Stopwatch()..start();
    var now = const <Node>[];
    for (var round = 0; watch.elapsed < within; round++) {
      now = await nodes();
      if (_find(now, words) case final node?) return node;
      if (round >= 6 && round.isEven) {
        await drag(Point(size.x / 2, size.y * 0.72), Point(size.x / 2, size.y * 0.42));
      }
      await look(const Duration(milliseconds: 400));
    }
    throw StateError(
      '"$words" is not on screen, but:\n${now.map((node) => node.words.replaceAll('\n', ' | ')).join('\n')}',
    );
  }

  /// Taps the button with [words], or whatever else has them.
  Future<void> tap(String words) async {
    var node = await sees(words);
    // It may still be coming into place.
    for (var i = 0; i < 6; i++) {
      final before = node.place;
      node = await sees(words);
      if (node.place == before) break;
    }
    await touch(_middle(node.place));
    await look(const Duration(milliseconds: 700));
  }

  /// Writes [text] into [field] instead of what is there. A phone may keep the names of its fields to itself: then [at]
  /// counts them from the top.
  Future<void> type(String field, String text, {int at = 0}) async {
    final watch = Stopwatch()..start();
    while (true) {
      final fields = [
        for (final node in await nodes())
          if (node.writes) node,
      ]..sort((a, b) => a.place.top.compareTo(b.place.top));
      final node = _find(fields, field) ?? (at < fields.length && _unnamed(fields) ? fields[at] : null);
      if (node != null) {
        await touch(_middle(node.place));
        await look(const Duration(milliseconds: 900));
        await write(text);
        return look(const Duration(milliseconds: 500));
      }
      if (watch.elapsed > const Duration(seconds: 30)) throw StateError('There is no field "$field"');
      await look(const Duration(milliseconds: 400));
    }
  }

  /// Whether the screen reader's list has fields without a name.
  bool _unnamed(List<Node> fields) => fields.any((field) => !field.isNamed);

  static Point<double> _middle(Rectangle<double> place) =>
      Point(place.left + place.width / 2, place.top + place.height / 2);

  /// The smallest node that says [words] on a line of its own, a button before a text; else one that has them somewhere.
  Node? _find(List<Node> nodes, String words) {
    final shown =
        [
          for (final node in nodes)
            if (_middle(node.place).y > size.y * 0.03 && _middle(node.place).y < size.y * 0.97) node,
        ]..sort((a, b) {
          if (a.taps != b.taps) return a.taps ? -1 : 1;
          return (a.place.width * a.place.height).compareTo(b.place.width * b.place.height);
        });
    for (final node in shown) {
      if (node.words.split('\n').any((line) => line.trim() == words)) return node;
    }
    for (final node in shown) {
      if (node.words.contains(words)) return node;
    }
    return null;
  }
}
