import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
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
import 'package:imei_hub/core/error/failure.dart';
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
    final scope = ref.watch(accountProvider.select((account) => account?.scope));
    final canErase = ref.watch(accountProvider.select((account) => account?.canRequestErasure ?? false));
    return AppPage(
      bar: const TopBar('Privacy and data'),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 16 + MediaQuery.viewPaddingOf(context).bottom),
        // Nothing here is for somebody who is not signed in any more.
        child: scope == null
            ? null
            : Column(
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
                  _Requests(key: ValueKey(scope), canErase: canErase),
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
                  if (scope.isMerchant) const _LegalLinks(),
                ],
              ),
      ),
    );
  }
}

/// The two cards. Its key is whose data it is about, so what one account asked for never shows for the next one.
class _Requests extends ConsumerStatefulWidget {
  const _Requests({required this.canErase, super.key});

  final bool canErase;

  @override
  ConsumerState<_Requests> createState() => _RequestsState();
}

class _RequestsState extends ConsumerState<_Requests> {
  /// What the team has now. No route lists the requests and the controller only knows the last answer, so both are kept here
  /// while the page is open. On a later visit asking again answers with the request that still waits.
  final Map<DataRequestKind, DataRequest> _received = {};

  /// What the state of the controller is about.
  DataRequestKind? _asked;

  void _ask(DataRequestKind kind) {
    if (ref.read(dataRequestProvider).isRunning) return;
    setState(() => _asked = kind);
    final requests = ref.read(dataRequestProvider.notifier);
    unawaited(kind == DataRequestKind.erasure ? requests.requestErasure() : requests.requestExport());
  }

  Future<void> _askForErasure() async {
    final sure = await confirmErasure(context);
    if (sure && mounted) _ask(DataRequestKind.erasure);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataRequestProvider, (_, state) {
      if (state is! ActionDone<DataRequest>) return;
      Haptics.success();
      setState(() => _received[_asked!] = state.value);
    });
    final state = ref.watch(dataRequestProvider);
    // One request at a time: the button that waits for its answer is busy, the other one rests.
    bool isBusy(DataRequestKind kind) => state.isRunning && _asked == kind;
    Failure? failureOf(DataRequestKind kind) => _asked == kind ? state.failure : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        PrivacyRequestCard(
          icon: LucideIcons.fileDown,
          tone: Tone.accent,
          title: 'Copy of my data',
          text: 'Ask for a copy of the personal data we hold about you.',
          name: 'Data export',
          request: _received[DataRequestKind.export],
          failure: failureOf(DataRequestKind.export),
          button: AppButton(
            'Request data export',
            kind: ButtonKind.outline,
            height: 50,
            busy: isBusy(DataRequestKind.export),
            onTap: state.isRunning ? null : () => _ask(DataRequestKind.export),
          ),
        ),
        if (widget.canErase)
          PrivacyRequestCard(
            icon: LucideIcons.trash2,
            tone: Tone.danger,
            title: 'Delete my data',
            text:
                'Ask us to erase your name, email and device identifiers such as IMEIs. Payment records are kept because '
                'the law requires it.',
            name: 'Data deletion',
            request: _received[DataRequestKind.erasure],
            failure: failureOf(DataRequestKind.erasure),
            button: AppButton(
              'Request deletion',
              kind: ButtonKind.danger,
              height: 50,
              busy: isBusy(DataRequestKind.erasure),
              onTap: state.isRunning ? null : _askForErasure,
            ),
          )
        else
          PrivacyRequestCard(
            icon: LucideIcons.trash2,
            tone: Tone.danger,
            title: 'Delete my data',
            text: PrivacyRequestCard.merchantRank,
            button: AppButton(
              'Contact support',
              icon: LucideIcons.headset,
              kind: ButtonKind.outline,
              height: 50,
              onTap: () => Go.of(context).to(const AppDestination.tickets()),
            ),
          ),
      ],
    );
  }
}

/// The documents about the account's data that the shop has in force.
class _LegalLinks extends ConsumerWidget {
  const _LegalLinks();

  static const _links = [
    (LegalDocumentType.privacy, 'Privacy policy', LucideIcons.shield),
    (LegalDocumentType.terms, 'Terms of service', LucideIcons.fileText),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(
    ref.watch(shopConfigProvider),
    waiting: const SizedBox.shrink(),
    onRetry: () => ref.invalidate(shopConfigProvider),
    // The page works without them.
    failure: (_) => const SizedBox.shrink(),
    builder: (config) {
      final inForce = {for (final document in config.legalDocuments) document.type};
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
    },
  );
}
