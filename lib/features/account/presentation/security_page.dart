import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:imei_hub/features/account/presentation/password_page.dart';
import 'package:imei_hub/features/account/presentation/security_cards.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// What protects the account and the app on this phone.
class SecurityPage extends ConsumerWidget {
  const SecurityPage({required this.onTwoStep, super.key});

  /// Opens the page of two-step verification.
  final VoidCallback onTwoStep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    return AppPage(
      bar: const TopBar('Security'),
      // Signed out in the middle: the app leads elsewhere, and nothing of the account stays here.
      child: account == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, MediaQuery.paddingOf(context).bottom + 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (account.hasPassword) ..._protected(context, account) else ..._withoutPassword(account),
                  _TelegramRow(merchant: account.family.isMerchant),
                ],
              ),
            ),
    );
  }

  List<Widget> _protected(BuildContext context, AccountProfile account) => [
    _Protection(account),
    const SizedBox(height: 10),
    _PhoneRows(merchant: account.family.isMerchant),
    const SizedBox(height: 10),
    const _Title('Sign-in'),
    RowGroup(
      children: [
        _TwoStepRow(on: account.twoFactorEnabled, onTap: onTwoStep),
        LinkRow(
          icon: LucideIcons.lock,
          title: 'Password',
          note: 'Change your password',
          onTap: () =>
              unawaited(Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PasswordPage()))),
        ),
      ],
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
      child: Text(
        'Changing your password or two-step verification signs you out of your other devices.',
        style: AppType.small.copyWith(color: context.colors.inkFaint),
      ),
    ),
  ];

  List<Widget> _withoutPassword(AccountProfile account) => [
    const NoPasswordCard(),
    const SizedBox(height: 14),
    const TwoStepWaitsCard(),
    const SizedBox(height: 4),
    _PhoneRows(merchant: account.family.isMerchant),
  ];
}

class _Title extends StatelessWidget {
  const _Title(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: SectionTitle(title));
}

/// Says in one sentence what protects the account now.
class _Protection extends ConsumerWidget {
  const _Protection(this.account);

  final AccountProfile account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = ref.watch(phoneSettingsProvider) ?? const PhoneSettings();
    // Every merchant has a wallet; a customer may have no balance at all.
    final safe = account.family.isMerchant ? 'wallet' : 'account';
    final what = switch ((phone.unlock, account.twoFactorEnabled)) {
      (true, true) => 'Fingerprint and two-step verification are on.',
      (true, false) => 'Unlock with fingerprint is on.',
      (false, true) => 'Two-step verification is on.',
      (false, false) => phone.confirmPayments ? 'Every payment asks for your fingerprint.' : null,
    };
    return Stage(
      radius: BorderRadius.circular(22),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(17)),
            child: AppIcon(what == null ? LucideIcons.shield : LucideIcons.shieldCheck, size: 28, stroke: 1.8),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: AnimatedSwitcher(
              duration: context.motion(Motion.change),
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
              child: Column(
                key: ValueKey(what),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(what == null ? 'Protect your $safe' : 'Your $safe is protected', style: AppType.subheading),
                  const SizedBox(height: 2),
                  Text(
                    what ?? 'Choose below what keeps others out.',
                    style: AppType.small.copyWith(color: context.colors.stageInkSoft),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What is set for this phone alone.
class _PhoneRows extends ConsumerStatefulWidget {
  const _PhoneRows({required this.merchant});

  final bool merchant;

  @override
  ConsumerState<_PhoneRows> createState() => _PhoneRowsState();
}

class _PhoneRowsState extends ConsumerState<_PhoneRows> {
  /// The phone asks one question at a time.
  bool _asking = false;

  /// Only a merchant is offered to confirm payments. A customer who finds it turned on for this phone can turn it off, and the row
  /// stays after that.
  bool _confirmed = false;

  /// Changes a setting that keeps others out, once the owner of the phone has shown who they are.
  Future<void> _guarded(String reason, PhoneSettings Function(PhoneSettings settings) edit, {required bool on}) async {
    if (_asking) return;
    _asking = true;
    final notices = NoticeHost.of(context);
    final owner = ref.read(ownerCheckProvider);
    try {
      // A phone without a screen lock could never be unlocked again.
      final answer = on && !await owner.isAvailable() ? OwnerAnswer.unavailable : await owner.ask(reason);
      if (!mounted) return;
      if (answer == OwnerAnswer.confirmed) {
        // Why the last try did not work.
        notices.clear();
        ref.read(phoneSettingsProvider.notifier).change(edit);
      }
      if (ownerProblem(answer) case final problem?) {
        notices.problem(problem);
        Haptics.refusal();
      }
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stored = ref.watch(phoneSettingsProvider);
    final settings = stored ?? const PhoneSettings();
    _confirmed = _confirmed || settings.confirmPayments;
    // A shop can do without a store balance: then there is nothing to hide. Null is one that is not known yet.
    final hasBalance = widget.merchant || (ref.watch(walletCapabilitiesProvider)?.show ?? true);

    // Nothing can be changed before the stored settings are read.
    ValueChanged<bool>? known(ValueChanged<bool> change) => stored == null ? null : change;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('On this phone'),
        RowGroup(
          children: [
            SwitchRow(
              icon: LucideIcons.fingerprintPattern,
              title: 'Unlock with fingerprint',
              note: 'Or your screen lock',
              on: settings.unlock,
              onChanged: known(
                (on) => _guarded(
                  on ? 'Turn on unlock with fingerprint' : 'Turn off unlock with fingerprint',
                  (settings) => settings.copyWith(unlock: on),
                  on: on,
                ),
              ),
            ),
            if (widget.merchant || _confirmed)
              SwitchRow(
                icon: LucideIcons.wallet,
                title: 'Confirm every payment',
                note: 'Before the wallet is charged',
                on: settings.confirmPayments,
                onChanged: known(
                  (on) => _guarded(
                    on ? 'Confirm every payment from now on' : 'Stop confirming every payment',
                    (settings) => settings.copyWith(confirmPayments: on),
                    on: on,
                  ),
                ),
              ),
            if (hasBalance)
              SwitchRow(
                icon: LucideIcons.eyeOff,
                title: 'Hide my balance',
                note: 'Shown when you tap it',
                on: settings.hideBalance,
                onChanged: known(
                  (on) =>
                      ref.read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(hideBalance: on)),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TwoStepRow extends StatelessWidget {
  const _TwoStepRow({required this.on, required this.onTap});

  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = on ? 'On' : 'Off';
    // Beside a large text the badge would leave no room for the title.
    final large = context.largeText;
    return LinkRow(
      icon: LucideIcons.keyRound,
      title: 'Two-step verification',
      note: 'With your authenticator app',
      endText: large ? state : null,
      end: large ? null : StateBadge(state, tone: on ? Tone.success : Tone.quiet),
      onTap: onTap,
    );
  }
}

/// Whether a chat of Telegram can see the orders of the account. It comes last, so nothing moves when it is known; a shop
/// without a bot has no such row.
class _TelegramRow extends ConsumerWidget {
  const _TelegramRow({required this.merchant});

  final bool merchant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telegram = ref.watch(telegramProvider).value;
    if (telegram == null || telegram is TelegramUnavailable) return const SizedBox.shrink();
    return RiseIn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          const _Title('Connected apps'),
          RowGroup(
            children: [
              LinkRow(
                icon: LucideIcons.send,
                title: 'Telegram',
                note: merchant ? 'Order in a chat' : 'Order results in a chat',
                endText: telegram is TelegramConnected ? 'Connected' : 'Not connected',
                onTap: () => Go.of(context).to(const AppDestination.telegram()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
