import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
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

/// Asks a merchant to confirm the email address, and sends the email again. It closes once the address is confirmed.
class AccountEmailNotice extends ConsumerWidget {
  const AccountEmailNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offered = ref.watch(verificationResendOfferedProvider);
    if (offered) {
      ref
        // The link opens the website, so the person comes back from there with a confirmed address.
        ..listen(appActiveProvider, (_, active) {
          if (active) unawaited(ref.read(sessionControllerProvider.notifier).reloadAccount());
        })
        ..listen(resendVerificationProvider, (_, state) {
          if (state case ActionDone(value: VerificationMail.alreadyVerified)) {
            NoticeHost.of(context).done('Your email address is confirmed.');
          }
        });
    }
    return Opening(child: offered ? const _Card() : null);
  }
}

class _Card extends ConsumerWidget {
  const _Card();

  Future<void> _openMail(BuildContext context, WidgetRef ref) async {
    final notices = NoticeHost.of(context);
    if (!await ref.read(phoneProvider).openMailApp()) notices.problem('No email app was found on this phone.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(accountProvider.select((account) => account?.email ?? ''));
    final sending = ref.watch(resendVerificationProvider);
    final answer = switch (sending) {
      ActionDone(:final value) => value,
      _ => null,
    };
    return Padding(
      // The room that opens would cut the outline of the card.
      padding: const EdgeInsets.fromLTRB(1, 16, 1, 2),
      child: Surface(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 16),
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
                        liveRegion: answer != null,
                        child: Text(switch (answer) {
                          null => 'Open the link in the email we sent to $email.',
                          VerificationMail.sent => 'A new email is on its way to $email. Open the link in it.',
                          VerificationMail.alreadyVerified => 'Your email address is confirmed.',
                        }, style: AppType.small.copyWith(color: context.colors.inkFaint)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Refusal.of(sending.failure, padding: const EdgeInsets.only(top: 14)),
            if (answer != VerificationMail.alreadyVerified) ...[
              const SizedBox(height: 14),
              if (answer == VerificationMail.sent)
                AppButton(
                  'Open the email app',
                  kind: ButtonKind.outline,
                  small: true,
                  onTap: () => _openMail(context, ref),
                )
              else
                AppButton(
                  'Send the email again',
                  kind: ButtonKind.outline,
                  small: true,
                  busy: sending.isRunning,
                  onTap: ref.read(resendVerificationProvider.notifier).submit,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
