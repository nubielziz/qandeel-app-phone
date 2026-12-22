import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/emailed_link.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

/// The email address of the account. It cannot be changed here, so it is no box, and says who can. While it is not
/// verified, the link of the email can be pasted, and a merchant can ask for the email again.
class ProfileEmail extends ConsumerWidget {
  const ProfileEmail(this.account, {super.key});

  final AccountProfile account;

  void _tell(BuildContext context, ActionState<VerificationMail> sending) {
    final notices = NoticeHost.of(context);
    switch (sending) {
      case ActionDone(value: VerificationMail.sent):
        notices.done('We sent a new email to ${account.email}.');
      case ActionDone(value: VerificationMail.alreadyVerified):
        notices.done('Your email address is verified.');
      case ActionFailed(:final failure):
        notices.problem(failureText(failure));
        Haptics.refusal();
      case ActionIdle() || ActionRunning():
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(resendVerificationProvider, (_, next) => _tell(context, next));
    final offersEmail = ref.watch(verificationResendOfferedProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MergeSemantics(
          child: _Address(
            account.email,
            verified: account.isEmailVerified,
            note: account.isEmailVerified
                ? 'To change your email address, contact support.'
                : 'This address is not verified yet. Copy the link in the email we sent you and paste it here'
                      '${offersEmail ? '.' : ', or contact support for a new one.'}',
          ),
        ),
        if (!account.isEmailVerified) ...[
          const SizedBox(height: 10),
          const LinkWarning(),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                'Paste the link',
                kind: ButtonKind.outline,
                small: true,
                icon: LucideIcons.clipboardList,
                onTap: () => unawaited(pasteEmailedLink(context, ref)),
              ),
              if (offersEmail)
                AppButton(
                  'Send the email again',
                  kind: ButtonKind.outline,
                  small: true,
                  icon: LucideIcons.mail,
                  busy: ref.watch(resendVerificationProvider).isRunning,
                  onTap: ref.read(resendVerificationProvider.notifier).submit,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Address extends StatelessWidget {
  const _Address(this.email, {required this.verified, required this.note});

  final String email;
  final bool verified;
  final String note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Email address', style: AppType.smallStrong),
        const SizedBox(height: 7),
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
          decoration: BoxDecoration(color: colors.sunken, borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              AppIcon(LucideIcons.lock, size: 17, color: colors.inkFaint),
              const SizedBox(width: 9),
              Expanded(
                // A badge without room beside the address stands under it.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 9,
                  runSpacing: 6,
                  children: [
                    Text(
                      email,
                      style: AppType.body.copyWith(fontWeight: FontWeight.w500, color: colors.inkSoft),
                    ),
                    verified
                        ? const StateBadge('Verified', tone: Tone.success, icon: LucideIcons.check)
                        : const StateBadge('Not verified', tone: Tone.warning, icon: LucideIcons.triangleAlert),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Text(note, style: AppType.small.copyWith(color: colors.inkFaint)),
      ],
    );
  }
}
