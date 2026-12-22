import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/account/presentation/two_factor_form.dart';

/// Two-step verification is on: what that means, and turning it off with a code.
class TwoFactorOn extends ConsumerWidget {
  const TwoFactorOn({required this.action, super.key});

  final ActionState<bool> action;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return TwoFactorForm(
      button: 'Turn off',
      kind: ButtonKind.danger,
      note: 'Turning it off signs you out of your other devices.',
      busy: action.isRunning,
      failure: switch (action.failure) {
        // Another device was faster: the page told it with a notice.
        ApiFailure(code: 'TWOFA_ALREADY_ENABLED' || 'TWOFA_NOT_ENABLED') => null,
        final failure => failure,
      },
      onSend: (code) => unawaited(ref.read(twoFactorProvider.notifier).disable(code)),
      builder: (context, codeField) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnnotatedRegion(
              value: systemBars(context, overDark: true, ground: colors.page),
              child: Stage(
                radius: Stage.headCorners,
                child: Column(
                  children: [
                    const TopBar(TwoFactorForm.title, color: AppColors.onStage),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 10, 28, 26),
                      child: Column(
                        children: [
                          Container(
                            width: 78,
                            height: 78,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.stageQuiet,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: const AppIcon(LucideIcons.shieldCheck, size: 40, stroke: 1.7),
                          ),
                          const SizedBox(height: 16),
                          // It takes the place of the set-up without a word of its own.
                          Semantics(
                            header: true,
                            liveRegion: true,
                            child: const Text(
                              'Two-step verification is on',
                              textAlign: TextAlign.center,
                              style: AppType.title,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your account asks for a code from your authenticator app every time you sign in.',
                            textAlign: TextAlign.center,
                            style: AppType.body.copyWith(color: colors.stageInkSoft),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppPage.side, 18, AppPage.side, AppPage.side),
              child: Surface(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: const Text('Turn off two-step verification', style: AppType.subheading),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Enter a current code from your authenticator app to turn it off.',
                      style: AppType.body.copyWith(color: colors.inkSoft),
                    ),
                    const SizedBox(height: 16),
                    codeField,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
