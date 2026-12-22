import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';

/// The boxes of a form by the names the API gives them: the focus of each, what is wrong with it, and the way to the first wrong
/// one. What no box can say is the [refusal] of the whole form.
final class FormBoxes {
  /// [names] are the boxes in the order they are drawn; a form whose controller sorts its failures itself has none to give. [codes]
  /// names the box that tells a refusal of the whole form. [words] are for a form that says more about a wrong field.
  FormBoxes(this._names, {this._codes = const {}, this._words = fieldText});

  final List<String> _names;
  final Map<String, String> _codes;
  final String Function(FieldFailure) _words;

  final _places = <String, _Box>{};
  final _entries = <String, FocusNode>{};
  final _wrong = <String, String>{};

  /// Why the last try was refused, as far as no box says it.
  Failure? get refusal => _refusal;
  Failure? _refusal;

  /// Counts how often a wrong box was led to: the same sentence shakes its box again.
  int get attempt => _attempt;
  int _attempt = 0;

  /// The sentence under a box.
  String? operator [](String name) => _wrong[name];

  /// Stands around a box with its name and its sentence.
  Widget box(String name, Widget child) =>
      Focus(key: ValueKey(name), focusNode: _places[name] ??= _Box(), includeSemantics: false, child: child);

  /// The focus of a box that is typed into. The one of any other control in a [box] is found without it.
  FocusNode focusOf(String name) => _entries[name] ??= FocusNode();

  /// Takes over how the last try ended and leads to the first wrong box; a new try and one that went well have no [failure]. Runs
  /// within `setState`.
  void follow(Failure? failure) {
    _wrong.clear();
    _refusal = null;
    if (failure == null) return;
    final fields = switch (failure) {
      ValidationFailure(:final fields) || ApiFailure(:final fields) => fields,
      _ => const <FieldFailure>[],
    };
    for (final name in _names) {
      for (final field in fields) {
        if (field.field == name) _wrong.putIfAbsent(name, () => _words(field));
      }
    }
    if (_codes[failure.code] case final name?) {
      _wrong[name] = failureText(failure);
    } else if (fields.isEmpty || !fields.every((field) => _names.contains(field.field))) {
      _refusal = failure;
    }
    // Nothing covers the refusal of the whole form.
    _wrong.isEmpty ? FocusManager.instance.primaryFocus?.unfocus() : leadTo(_wrong.keys.first);
  }

  /// A box that changed is no longer the one that was refused.
  void changed(String name) => _wrong.remove(name);

  /// Leads into a box, with its name and its sentence in view. Runs within `setState` when the box has a sentence.
  void leadTo(String name) {
    _attempt++;
    WidgetsBinding.instance
      // Only with the next frame the box takes the focus again and has its sentence.
      ..addPostFrameCallback((_) {
        final place = _places[name];
        if (place == null || !(place.context?.mounted ?? false)) return;
        final typed = _entries[name];
        final entry = typed?.context?.mounted ?? false ? typed : place.traversalDescendants.firstOrNull;
        entry == null ? FocusManager.instance.primaryFocus?.unfocus() : entry.requestFocus();
        // The focus alone does not bring back a box that has it already and was scrolled away on the way to the button.
        _show(entry ?? place, Motion.change, opening: true);
      })
      ..ensureVisualUpdate();
  }

  void dispose() {
    for (final node in [..._entries.values, ..._places.values]) {
      node.dispose();
    }
  }
}

/// Where a box of a form stands. It takes no focus itself.
class _Box extends FocusNode {
  _Box() : super(canRequestFocus: false, skipTraversal: true);
}

/// Closes the keyboard when the form is really on its way. One that is refused at once keeps it for the box that is wrong.
Future<void> closeKeyboardOnceSent(bool Function() sending) async {
  await WidgetsBinding.instance.endOfFrame;
  if (sending()) FocusManager.instance.primaryFocus?.unfocus();
}

/// Keeps the box with the focus in view with its name and its sentence, also while the keyboard comes: Flutter by itself only looks
/// after the line that is typed.
class BoxInView extends StatefulWidget {
  const BoxInView({required this.child, super.key});

  /// What scrolls the boxes.
  final Widget child;

  @override
  State<BoxInView> createState() => _BoxInViewState();
}

class _BoxInViewState extends State<BoxInView> {
  /// The heights of what is seen and of what is left to scroll.
  (double, double)? _room;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusMoved);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusMoved);
    super.dispose();
  }

  void _focusMoved() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _showFocused(Motion.change);
  });

  /// The keyboard or a sentence took or gave room. Who does not type has gone on, wherever the focus is.
  bool _roomChanged(ScrollMetricsNotification change) {
    final room = (change.metrics.viewportDimension, change.metrics.maxScrollExtent);
    // It also comes when the person has scrolled, who then stays there.
    if (room == _room) return false;
    _room = room;
    if (FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null) {
      _showFocused(Motion.touch);
    }
    return false;
  }

  void _showFocused(Duration duration) {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (context == null || !context.mounted || context.findAncestorStateOfType<_BoxInViewState>() != this) return;
    _show(focus!, duration);
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(onNotification: _roomChanged, child: widget.child);
}

/// Scrolls to the box around [focus]. Where there is no room for all of it, its name goes first: what is typed and what is wrong
/// with it stand at its lower end. Where even that is too much, it scrolls to what has the focus. The sentence of a box can be
/// [opening] still.
void _show(FocusNode focus, Duration duration, {bool opening = false}) {
  const margin = 14.0;
  final context = focus.context!;
  final box = focus.ancestors.whereType<_Box>().firstOrNull?.context ?? context;
  final (part, whole) = (context.findRenderObject()! as RenderBox, box.findRenderObject()! as RenderBox);
  final room = (RenderAbstractViewport.maybeOf(whole) as RenderBox?)?.size.height ?? double.infinity;
  final all = (Offset.zero & whole.size).inflate(margin);
  final free = room - all.height;
  final sentence = opening && free > 0 ? math.min(free, MediaQuery.textScalerOf(context).scale(44)) : 0.0;
  final seen = Rect.fromLTRB(all.left, free < 0 ? all.bottom - room : all.top, all.right, all.bottom + sentence);
  final fits = part.localToGlobal(Offset.zero, ancestor: whole).dy >= seen.top;
  (fits ? whole : part).showOnScreen(
    rect: fits ? seen : (Offset.zero & part.size).inflate(margin),
    duration: context.motion(duration),
    curve: Motion.enterCurve,
  );
}
