import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/data_request_controller.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';
import 'package:imei_hub/features/account/presentation/privacy_erasure_sheet.dart';
import 'package:imei_hub/features/account/presentation/privacy_request_card.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

/// Asking for a copy of the account's data, or for its erasure. The team answers both by hand.
class PrivacyPage extends ConsumerWidget {
  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final account = ref.watch(accountProvider);
    return AppPage(
      bar: const TopBar('Privacy and data'),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 16 + MediaQuery.viewPaddingOf(context).bottom),
        // Nothing here is for somebody who is not signed in any more.
        child: account == null
            ? null
            : Column(
                // A yes to the question about one account's data never counts for the next one.
                key: ValueKey(account.scope),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      'Ask for a copy of your data or ask us to delete it. Our team handles both by hand.',
                      style: AppType.body.copyWith(color: colors.inkSoft),
                    ),
                  ),
                  const _ExportCard(),
                  if (account.canRequestErasure) const _ErasureCard() else const _MerchantCard(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: context.lineOf(AppType.small),
                          child: Center(child: AppIcon(LucideIcons.mail, size: 17, color: colors.inkFaint)),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Our team follows up by email. Nothing is sent automatically.',
                            style: AppType.small.copyWith(color: colors.inkSoft),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (account.family.isMerchant) const _LegalLinks(),
                ],
              ),
      ),
    );
  }
}

/// Each kind of request has a controller of its own: the answer to one stays on screen while the other is asked for, and both
/// are forgotten with the account. No route lists the requests; asking again answers with the one that still waits.
final _requestProvider = NotifierProvider.autoDispose
    .family<DataRequestController, ActionState<DataRequest>, DataRequestKind>((_) => DataRequestController());

void _feelAnswer(ActionState<DataRequest>? _, ActionState<DataRequest> state) {
  if (state is ActionDone<DataRequest>) Haptics.success();
}

class _ExportCard extends ConsumerWidget {
  const _ExportCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = _requestProvider(DataRequestKind.export);
    ref.listen(provider, _feelAnswer);
    final state = ref.watch(provider);
    return PrivacyRequestCard(
      icon: LucideIcons.fileDown,
      tone: Tone.accent,
      title: 'Copy of my data',
      text: 'Ask for a copy of the personal data we hold about you.',
      state: state,
      button: AppButton(
        'Request data export',
        kind: ButtonKind.outline,
        height: 50,
        busy: state.isRunning,
        onTap: () => ref.read(provider.notifier).requestExport(),
      ),
    );
  }
}

const _eraseTitle = 'Delete my data';

class _ErasureCard extends ConsumerWidget {
  const _ErasureCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = _requestProvider(DataRequestKind.erasure);
    ref.listen(provider, _feelAnswer);
    final state = ref.watch(provider);
    return PrivacyRequestCard(
      icon: LucideIcons.trash2,
      tone: Tone.danger,
      title: _eraseTitle,
      text:
          'Ask us to erase your name, email and device identifiers such as IMEIs. Payment records are kept because the law '
          'requires it.',
      state: state,
      button: AppButton(
        'Request deletion',
        kind: ButtonKind.danger,
        height: 50,
        busy: state.isRunning,
        onTap: () async {
          final sure = await confirmErasure(context);
          if (sure && context.mounted) await ref.read(provider.notifier).requestErasure();
        },
      ),
    );
  }
}

/// A merchant's data is erased only after the team moved the account to the retail rank.
class _MerchantCard extends StatelessWidget {
  const _MerchantCard();

  @override
  Widget build(BuildContext context) => PrivacyRequestCard(
    icon: LucideIcons.trash2,
    tone: Tone.danger,
    title: _eraseTitle,
    text: PrivacyRequestCard.merchantRank,
    button: AppButton(
      'Contact support',
      icon: LucideIcons.headset,
      kind: ButtonKind.outline,
      height: 50,
      onTap: () => Go.of(context).to(const AppDestination.tickets()),
    ),
  );
}

/// The documents about the account's data that the shop has in force. The page works without them.
class _LegalLinks extends ConsumerWidget {
  const _LegalLinks();

  static const _links = [
    (LegalDocumentType.privacy, 'Privacy policy', LucideIcons.shield),
    (LegalDocumentType.terms, 'Terms of service', LucideIcons.fileText),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inForce = {
      for (final document in ref.watch(shopConfigProvider).value?.legalDocuments ?? const <LegalDocument>[])
        document.type,
    };
    final rows = [
      for (final (type, title, icon) in _links)
        if (inForce.contains(type))
          LinkRow(
            icon: icon,
            title: title,
            end: AppIcon(LucideIcons.externalLink, size: 17, color: context.colors.inkFaint),
            onTap: () => Go.of(context).to(AppDestination.sitePage(type.wire)),
          ),
    ];
    return rows.isEmpty ? const SizedBox.shrink() : RowGroup(children: rows);
  }
}
