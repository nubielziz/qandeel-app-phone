import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/link_sent_page.dart';
import 'package:imei_hub/features/auth/presentation/sign_in_form.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;

/// Asks for the address an emailed link goes to: one that signs in, or one that sets a password.
class LinkRequestPage extends ConsumerStatefulWidget {
  const LinkRequestPage.signIn({super.key, this.email = ''}) : _kind = LinkKind.signIn;
  const LinkRequestPage.password({super.key, this.email = ''}) : _kind = LinkKind.password;

  final LinkKind _kind;

  /// What was typed on the page before.
  final String email;

  @override
  ConsumerState<LinkRequestPage> createState() => _LinkRequestPageState();
}

class _LinkRequestPageState extends ConsumerState<LinkRequestPage> {
  late final _email = TextEditingController(text: widget.email);
  final _boxes = FormBoxes(const ['email']);

  bool get _setsPassword => widget._kind == LinkKind.password;

  ProviderListenable<ActionState<String>> get _request =>
      _setsPassword ? passwordLinkRequestProvider : signInLinkRequestProvider;

  @override
  void dispose() {
    _email.dispose();
    _boxes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    unawaited(
      _setsPassword
          ? ref.read(passwordLinkRequestProvider.notifier).submit(_email.text)
          : ref.read(signInLinkRequestProvider.notifier).submit(_email.text),
    );
    await closeKeyboardOnceSent(() => mounted && ref.read(_request).isRunning);
  }

  void _answered(ActionState<String>? _, ActionState<String> now) {
    setState(() => _boxes.follow(now.failure));
    // Who went back while it was sent is on another page already, which must stay.
    if (now case ActionDone(value: final address) when ModalRoute.of(context)?.isCurrent ?? false) {
      // It stays under the next page, so that an address that was mistyped is put right here.
      unawaited(
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => LinkSentPage(kind: widget._kind, email: address),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(_request, _answered);
    return SignInForm(
      title: _setsPassword ? 'Reset your password' : 'Email me a sign-in link',
      text: _setsPassword ? 'Enter your email and we will send you a link to choose a new password.' : 'We email you a link that signs you in, so there is no password to type. It works for an account you already have.',
      children: [
        EmailField(
          controller: _email,
          boxes: _boxes,
          onChanged: () => setState(() {}),
          note: _setsPassword ? 'Signed in with an email link so far? Use this to set your first password.' : null,
          action: TextInputAction.send,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        const SecurityCheckCard(),
        const SizedBox(height: 14),
        Refusal.of(_boxes.refusal, padding: const EdgeInsets.only(bottom: 14)),
        AppButton(
          _setsPassword ? 'Email me a reset link' : 'Email me the link',
          onTap: _submit,
          busy: ref.watch(_request).isRunning,
        ),
      ],
    );
  }
}
