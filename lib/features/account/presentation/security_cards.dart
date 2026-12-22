import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';

/// Tells an account without a password how it signs in, and leads to the email that sets one.
class NoPasswordCard extends StatelessWidget {
  const NoPasswordCard({super.key});

  @override
  Widget build(BuildContext context) => _Card(
    icon: LucideIcons.mail,
    tone: Tone.accent,
    title: 'You sign in with email links',
    text: 'You have not chosen a password yet. Email yourself a link to set one, or keep signing in with email links.',
    action: AppButton(
      'Create a password',
      kind: ButtonKind.outline,
      icon: LucideIcons.lock,
      height: 50,
      onTap: () => Go.of(context).to(const AppDestination.forgotPassword()),
    ),
  );
}

/// Two-step verification of an account without a password: it is asked after the password, so it has to wait for one.
class TwoStepWaitsCard extends StatelessWidget {
  const TwoStepWaitsCard({super.key});

  @override
  Widget build(BuildContext context) => const _Card(
    icon: LucideIcons.keyRound,
    title: 'Two-step verification',
    badge: StateBadge('Off'),
    text: 'It adds a code to password sign-in. Create a password first, then come back here to turn it on.',
  );
}

/// An icon, a title and what it means, with a button under them.
class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.title, required this.text, this.tone, this.badge, this.action});

  final LucideIcon icon;
  final Tone? tone;
  final String title;
  final Widget? badge;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(icon, tone: tone, size: 42, iconSize: 21, round: false),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The badge goes under a title that needs the whole line.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Heading(Text(title, style: AppType.subheading)),
                      ?badge,
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(text, style: AppType.body.copyWith(color: context.colors.inkSoft)),
                ],
              ),
            ),
          ],
        ),
        if (action case final action?) ...[const SizedBox(height: 14), action],
      ],
    ),
  );
}
