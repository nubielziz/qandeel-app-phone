import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/wallet/application/return_check_controller.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_notices.dart';

/// Follows a top-up after its payment page was left, and says how it ended.
class WalletReturnCard extends ConsumerWidget {
  const WalletReturnCard(this.topUp, {required this.onClose, super.key});

  final int topUp;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = returnCheckProvider(topUp);
    ref.listen(provider, (_, check) {
      if (check is PaymentCredited) Haptics.success();
      if (check is PaymentRejected) Haptics.refusal();
    });
    final check = ref.watch(provider);
    final (icon, tone, title, text) = switch (check) {
      AwaitingPayment() => (
        null,
        Tone.quiet,
        'Waiting for your payment to be confirmed',
        'This usually takes a few seconds. You can keep this page open.',
      ),
      PaymentInReview() => (
        null,
        Tone.quiet,
        'Payment received',
        'Your balance is credited as soon as the payment is confirmed. We will email you.',
      ),
      PaymentCredited(:final arrived) => (
        LucideIcons.circleCheck,
        Tone.success,
        'Top-up credited',
        '${moneyText(ref, arrived)} was added to your wallet.',
      ),
      PaymentRejected(:final reason) => (
        LucideIcons.circleX,
        Tone.danger,
        'Top-up rejected',
        ['Nothing was added to your balance.', if (reason != null && reason.isNotEmpty) 'Reason: $reason'].join('\n'),
      ),
      PaymentCancelled() => (LucideIcons.ban, Tone.quiet, 'Top-up cancelled', 'Nothing was added to your balance.'),
      CheckTimedOut() => (
        LucideIcons.clock,
        Tone.warning,
        'Still waiting for confirmation',
        'We could not confirm the payment yet. You do not need to stay here: your balance is credited as soon as the '
            'payment is confirmed, and we will email you.',
      ),
      TopUpNotAvailable() => (
        LucideIcons.circleAlert,
        Tone.warning,
        'We could not find this top-up',
        'The link may belong to another account. Check the list of top-ups below.',
      ),
    };
    return WalletCard(
      live: true,
      leading: icon == null
          ? OrbitSpinner(size: 38, color: context.colors.accentInk, track: context.colors.line)
          : IconTile(icon, tone: tone, size: 38),
      title: title,
      text: text,
      end: check.isOver
          ? AppIconButton(LucideIcons.x, label: 'Close', size: 19, color: context.colors.inkSoft, onTap: onClose)
          : null,
      action: check is TopUpNotAvailable
          ? null
          : LinkButton(
              'View top-up',
              icon: LucideIcons.arrowRight,
              onTap: () => Go.of(context).to(AppDestination.topUp(topUp)),
            ),
    );
  }
}
