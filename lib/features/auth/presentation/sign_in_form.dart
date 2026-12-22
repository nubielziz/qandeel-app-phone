import 'dart:math' as math;

import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:material_ui/material_ui.dart';

/// What a new password has to be, under its box.
const passwordRules =
    'Use 10 to 128 characters with at least 5 different ones. Avoid common words, number sequences and parts of your name or '
    'email.';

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
        return BoxInView(
          child: SingleChildScrollView(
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
                      FormHead(title, text, after: 24),
                      ...children,
                    ],
                  ),
                  if (foot case final foot?) Padding(padding: const EdgeInsets.only(top: 16), child: foot),
                ],
              ),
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

/// The address of an account: the box `email` of [boxes].
class EmailField extends StatelessWidget {
  const EmailField({
    required this.controller,
    required this.boxes,
    required this.onChanged,
    super.key,
    this.note,
    this.action = TextInputAction.next,
    this.autofill = const [AutofillHints.email],
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FormBoxes boxes;

  /// Runs after the box has forgotten what was wrong with it.
  final VoidCallback onChanged;
  final String? note;
  final TextInputAction action;
  final Iterable<String> autofill;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => boxes.box(
    'email',
    AppField(
      label: 'Email address',
      hint: 'name@example.com',
      icon: LucideIcons.mail,
      controller: controller,
      focus: boxes.focusOf('email'),
      error: boxes['email'],
      attempt: boxes.attempt,
      note: note,
      keyboard: TextInputType.emailAddress,
      action: action,
      autofill: autofill,
      onChanged: (_) {
        boxes.changed('email');
        onChanged();
      },
      onSubmitted: onSubmitted,
    ),
  );
}
