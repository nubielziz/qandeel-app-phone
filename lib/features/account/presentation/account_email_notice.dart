import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/emailed_link.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// Asks a merchant to confirm the email address: takes the link of the email, and sends the email again. It closes once the
/// address is confirmed.
class AccountEmailNotice extends ConsumerWidget {
  const AccountEmailNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(verificationResendOfferedProvider)) return const Opening(child: null);
    ref
      // The link opens the website, so the person comes back from there with a confirmed address.
      ..listen(appActiveProvider, (_, active) {
        if (active) unawaited(ref.read(sessionControllerProvider.notifier).reloadAccount());
      })
      ..listen(resendVerificationProvider, (_, state) {
        if (_isConfirmed(state)) NoticeHost.of(context).done('Your email address is confirmed.');
      });
    return Opening(child: _isConfirmed(ref.watch(resendVerificationProvider)) ? null : const _Card());
  }
}

/// The API can know it before the account was read again.
bool _isConfirmed(ActionState<VerificationMail> state) => switch (state) {
  ActionDone(value: VerificationMail.alreadyVerified) => true,
  _ => false,
};

class _Card extends ConsumerWidget {
  const _Card();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(accountProvider.select((account) => account?.email ?? ''));
    final sending = ref.watch(resendVerificationProvider);
    final sent = switch (sending) {
      ActionDone(value: VerificationMail.sent) => true,
      _ => false,
    };
    return Padding(
      // The room that opens would cut the outline of the card.
      padding: const EdgeInsets.fromLTRB(1, 16, 1, 2),
      child: Surface(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const IconTile(LucideIcons.mail, tone: Tone.warning),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: const Text('Confirm your email address', style: AppType.bodyStrong),
                      ),
                      Semantics(
                        liveRegion: sent,
                        child: Text(
                          sent
                              ? 'A new email is on its way to $email. Copy the link in it and paste it here.'
                              : 'Copy the link in the email we sent to $email and paste it here.',
                          style: AppType.small.copyWith(color: context.colors.inkFaint),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Refusal.of(sending.failure, padding: const EdgeInsets.only(top: 14)),
            const SizedBox(height: 14),
            const LinkWarning(),
            const SizedBox(height: 14),
            AppButton(
              'Paste the link',
              icon: LucideIcons.clipboardList,
              kind: ButtonKind.outline,
              small: true,
              onTap: () => unawaited(pasteEmailedLink(context, ref)),
            ),
            const SizedBox(height: 4),
            if (sent)
              AppButton('Open your mail app', kind: ButtonKind.text, onTap: () => unawaited(openMailApp(context, ref)))
            else
              AppButton(
                'Send the email again',
                kind: ButtonKind.text,
                busy: sending.isRunning,
                onTap: ref.read(resendVerificationProvider.notifier).submit,
              ),
          ],
        ),
      ),
    );
  }
}
