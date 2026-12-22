import 'dart:math' as math;

import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:material_ui/material_ui.dart';

/// The page of a short form for whoever is not signed in: the logo, what the form is for, its parts, and a last line at the foot
/// of the phone.
class SignInForm extends StatelessWidget {
  const SignInForm({required this.title, required this.text, required this.children, super.key, this.foot});

  static const _side = 20.0;
  static const _top = 8.0;

  final String title;
  final String text;
  final List<Widget> children;
  final Widget? foot;

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar(''),
    child: LayoutBuilder(
      builder: (context, room) {
        final end = 10 + MediaQuery.viewPaddingOf(context).bottom;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(_side, _top, _side, end),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: math.max(0, room.maxHeight - _top - end)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(alignment: Alignment.centerLeft, child: _Logo()),
                    const SizedBox(height: 14),
                    Heading.page(Text(title, style: AppType.largeTitle)),
                    const SizedBox(height: 6),
                    Text(text, style: AppType.body.copyWith(color: context.colors.inkSoft)),
                    const SizedBox(height: 24),
                    ...children,
                  ],
                ),
                if (foot case final foot?) Padding(padding: const EdgeInsets.only(top: 16), child: foot),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Logo extends StatelessWidget {
  const _Logo();

  /// The empty edge of the picture, so that the letters start where the title does.
  static const _edge = Offset(-4, 0);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Transform.translate(
      offset: _edge,
      child: Image(
        image: AssetImage(dark ? 'assets/images/logo-mark-inverse.webp' : 'assets/images/logo-mark.webp'),
        width: 72,
        height: 54,
        semanticLabel: 'IMEI-HUB',
      ),
    );
  }
}

/// The address of an account.
class EmailField extends StatelessWidget {
  const EmailField({
    required this.controller,
    required this.focus,
    required this.error,
    required this.attempt,
    super.key,
    this.note,
    this.action = TextInputAction.next,
    this.autofill = const [AutofillHints.email],
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String? error;
  final int attempt;
  final String? note;
  final TextInputAction action;
  final Iterable<String> autofill;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => AppField(
    label: 'Email address',
    hint: 'name@example.com',
    icon: LucideIcons.mail,
    controller: controller,
    focus: focus,
    error: error,
    attempt: attempt,
    note: note,
    keyboard: TextInputType.emailAddress,
    action: action,
    autofill: autofill,
    onSubmitted: onSubmitted,
  );
}

/// Leads to a wrong box. The focus alone does not bring back a box that has it already and was scrolled away on the way to the
/// button.
void goToBox(FocusNode box) {
  box.requestFocus();
  final context = box.context!;
  final field = context.findRenderObject()! as RenderBox;
  field.showOnScreen(
    // Its name and its problem come along.
    rect: (Offset.zero & field.size).inflate(MediaQuery.textScalerOf(context).scale(48)),
    duration: context.motion(Motion.change),
    curve: Motion.enterCurve,
  );
}

/// What a refused form says: a sentence under each wrong box, and what no box can say over its button.
@immutable
final class FormProblems {
  const FormProblems(this._sentences, {this.rest});

  /// [boxes] are the names of the form's boxes, as they are drawn. A problem of anything else is part of the [rest], so that none
  /// is swallowed.
  factory FormProblems.of(Failure? failure, {required List<String> boxes}) {
    final fields = switch (failure) {
      ValidationFailure(:final fields) || ApiFailure(:final fields) => fields,
      _ => const <FieldFailure>[],
    };
    final sentences = <String, String>{};
    for (final box in boxes) {
      for (final field in fields) {
        if (field.field == box) sentences.putIfAbsent(box, () => fieldText(field));
      }
    }
    final toldAll = fields.isNotEmpty && fields.every((field) => boxes.contains(field.field));
    return FormProblems(sentences, rest: toldAll ? null : failure);
  }

  /// In the order the boxes are drawn.
  final Map<String, String> _sentences;
  final Failure? rest;

  String? operator [](String box) => _sentences[box];

  /// The box to go to.
  String? get first => _sentences.keys.firstOrNull;
}
