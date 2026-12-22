import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/wallet/domain/wallet_rules.dart';

/// Why a customer cannot use the balance now. The balance itself stays on show above.
class WalletNotices extends StatelessWidget {
  const WalletNotices(this.allows, {super.key});

  final WalletCapabilities allows;

  @override
  Widget build(BuildContext context) {
    final support = LinkButton(
      'Contact support',
      icon: LucideIcons.arrowRight,
      onTap: () => Go.of(context).to(const AppDestination.support()),
    );
    return Column(
      children: [
        if (allows.isSwitchedOff)
          const WalletCard(
            leading: IconTile(LucideIcons.info, tone: Tone.accent, size: 38),
            title: 'The store balance is paused',
            text:
                'Adding funds and paying with your store balance are not available at the moment. '
                'Your balance is kept and stays visible here.',
          ),
        if (allows.frozenAt case final since?)
          WalletCard(
            leading: const IconTile(LucideIcons.lock, tone: Tone.warning, size: 38),
            title: 'Your balance is on hold',
            text:
                'Since ${formatDate(since)} your balance cannot be used to pay. It is still yours and stays here. '
                'Contact support if you have questions.',
            action: support,
          ),
        if (allows.isNegative)
          WalletCard(
            leading: const IconTile(LucideIcons.triangleAlert, tone: Tone.warning, size: 38),
            title: 'Your balance is below zero',
            text:
                'This happens, for example, after a card top-up was reversed. '
                'You cannot pay with your balance until it is above zero again.',
            action: support,
          ),
      ],
    );
  }
}

/// A card of the wallet that tells one thing: a picture, a title with a text, and what to do about it.
class WalletCard extends StatelessWidget {
  const WalletCard({
    required this.leading,
    required this.title,
    required this.text,
    super.key,
    this.action,
    this.end,
    this.live = false,
  });

  final Widget leading;
  final String title;
  final String text;
  final Widget? action;

  /// A button at the upper corner, to close the card.
  final Widget? end;

  /// Whether the text changes by itself and is read out then.
  final bool live;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, 0),
    child: Surface(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(14, 14, 12, 14), child: leading),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(0, 12, end == null ? 14 : 0, action == null ? 14 : 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    container: true,
                    liveRegion: live,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: AppType.bodyStrong),
                        const SizedBox(height: 2),
                        Text(text, style: AppType.small.copyWith(color: context.colors.inkSoft)),
                      ],
                    ),
                  ),
                  ?action,
                ],
              ),
            ),
          ),
          ?end,
        ],
      ),
    ),
  );
}
