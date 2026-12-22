import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/state/action_state.dart';

/// What a new password has to be, under its box.
const passwordRules =
    'Use 10 to 128 characters with at least 5 different ones. Avoid common words, number sequences and parts of your name or '
    'email.';

/// How the last try to send a form ended: a sentence for each box that is wrong, or why the whole form was refused.
final class FormAnswer {
  FormAnswer(this._boxes);

  /// The names the API gives to the boxes of this form.
  final Iterable<String> _boxes;

  /// By box, the first wrong one first.
  final Map<String, String> errors = {};
  Failure? refusal;

  /// Counts the refusals: the same sentence shakes its box again.
  int attempt = 0;

  /// A new try forgets the last answer.
  void follow(ActionState<Object?> state) {
    errors.clear();
    refusal = null;
    final failure = state.failure;
    if (failure == null) return;
    final fields = switch (failure) {
      ValidationFailure(:final fields) || ApiFailure(:final fields) => fields,
      _ => const <FieldFailure>[],
    };
    for (final field in fields) {
      if (_boxes.contains(field.field)) errors.putIfAbsent(field.field, () => fieldText(field));
    }
    if (errors.isEmpty) refusal = failure;
    attempt++;
  }

  /// A box that changed is no longer the one that was refused.
  void changed(String box) => errors.remove(box);

  /// Leads to the first wrong box. Nothing covers the refusal of the whole form.
  void lead(Map<String, FocusNode> focus) {
    final wrong = errors.keys.firstOrNull;
    wrong == null ? FocusManager.instance.primaryFocus?.unfocus() : focus[wrong]!.requestFocus();
  }
}

/// Closes the keyboard when the form is really on its way. One that is refused at once keeps it for the box that is
/// wrong.
Future<void> closeKeyboardOnceSent(bool Function() sending) async {
  await WidgetsBinding.instance.endOfFrame;
  if (sending()) FocusManager.instance.primaryFocus?.unfocus();
}

/// The name of a page and what it is for, over its form.
class FormHead extends StatelessWidget {
  const FormHead(this.title, this.text, {super.key, this.gap = 6, this.after = 20});

  final String title;
  final String text;
  final double gap;
  final double after;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: after),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, namesRoute: true, child: Text(title, style: AppType.largeTitle)),
        SizedBox(height: gap),
        Text(text, style: AppType.body.copyWith(color: context.colors.inkSoft)),
      ],
    ),
  );
}

/// The boxes of a form. The one with the focus stays in view with the sentence under it, also while the keyboard comes:
/// Flutter by itself only looks after the line that is typed.
class FormScroll extends StatefulWidget {
  const FormScroll({required this.child, super.key, this.waiting});

  final Widget child;

  /// What waits for the person and goes before the focus, such as a check that needs a tap.
  final GlobalKey? waiting;

  @override
  State<FormScroll> createState() => _FormScrollState();
}

class _FormScrollState extends State<FormScroll> {
  static const _margin = 14.0;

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
    if (mounted) _show(Motion.change);
  });

  /// The keyboard, a sentence or the check took or gave room.
  bool _roomChanged(ScrollMetricsNotification _) {
    _show(Motion.touch);
    return false;
  }

  void _show(Duration duration) {
    final part = (widget.waiting?.currentContext ?? _focused)?.findRenderObject();
    if (part is! RenderBox || !part.attached || !part.hasSize) return;
    part.showOnScreen(
      rect: (Offset.zero & part.size).inflate(_margin),
      duration: context.motion(duration),
      curve: Motion.enterCurve,
    );
  }

  BuildContext? get _focused {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null || focused.findAncestorStateOfType<_FormScrollState>() != this) return null;
    var box = focused;
    focused.visitAncestorElements((element) {
      final whole = element.widget is AppField;
      if (whole) box = element;
      return !whole;
    });
    return box;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: _roomChanged,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 24),
      child: widget.child,
    ),
  );
}

/// The refusal over the button of a form. With large text on a small phone it scrolls, so that it is never higher than
/// [height] and the button keeps its place.
class RefusalRoom extends StatelessWidget {
  const RefusalRoom(this.failure, {required this.height, super.key});

  final Failure? failure;
  final double height;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: height),
    child: SingleChildScrollView(child: Refusal.of(failure, padding: const EdgeInsets.only(bottom: 14))),
  );
}

/// The bar under a form: why it was refused, its button, and a last line that gives its room to the keyboard.
class FormBar extends StatelessWidget {
  const FormBar({required this.refusal, required this.button, super.key, this.last});

  final Failure? refusal;
  final Widget button;
  final Widget? last;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return BottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RefusalRoom(refusal, height: (MediaQuery.sizeOf(context).height - keyboard) / 3),
          button,
          if (last case final last?)
            Opening(
              child: keyboard > 0
                  ? null
                  : Container(width: double.infinity, padding: const EdgeInsets.only(top: 10), child: last),
            ),
        ],
      ),
    );
  }
}
