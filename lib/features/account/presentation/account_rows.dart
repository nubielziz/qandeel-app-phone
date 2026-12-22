import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/account/application/api_keys_controller.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:imei_hub/features/content/application/content_controllers.dart';
import 'package:imei_hub/features/content/domain/site_page.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

/// A part of the account page under its small title.
class AccountSection extends StatelessWidget {
  const AccountSection({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 2, 9),
        child: Semantics(
          header: true,
          child: Text(title, style: AppType.smallStrong.copyWith(color: context.colors.inkFaint)),
        ),
      ),
      child,
    ],
  );
}

/// A row that opens another page of the app.
class _Row extends StatelessWidget {
  const _Row(this.icon, this.title, this.destination, {this.note, this.badge, this.end, this.endText});

  final LucideIcon icon;
  final String title;
  final AppDestination destination;
  final String? note;

  /// A state at the end of the row. Large text has no room for it there: its words then stand under the title.
  final StateBadge? badge;
  final Widget? end;
  final String? endText;

  @override
  Widget build(BuildContext context) {
    final large = context.largeText;
    return LinkRow(
      icon: icon,
      title: title,
      note: note,
      end: large ? end : badge ?? end,
      endText: large ? badge?.label ?? endText : endText,
      onTap: () => Go.of(context).to(destination),
    );
  }
}

/// The orders, the balance and a merchant's invoices, each with its one number.
class MoneyRows extends ConsumerWidget {
  const MoneyRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    if (account == null) return const SizedBox.shrink();
    final merchant = account.family.isMerchant;
    // Whether the shop offers a store balance is known once the wallet was read: until then the row stays.
    final offered = merchant || (ref.watch(walletCapabilitiesProvider)?.show ?? true);
    return AccountSection(
      title: 'Orders and money',
      child: RowGroup(
        children: [
          _Row(
            LucideIcons.listOrdered,
            merchant ? 'Orders' : 'My orders',
            const AppDestination.orders(),
            endText: merchant ? _running(ref) : _total(ref),
          ),
          if (offered)
            _Row(
              LucideIcons.wallet,
              merchant ? 'Wallet' : 'Store balance',
              const AppDestination.wallet(),
              endText: _balance(ref),
            ),
          if (account.canUseInvoices)
            _Row(LucideIcons.receipt, 'Invoices', const AppDestination.invoices(), badge: _unpaid(ref)),
        ],
      ),
    );
  }

  static String? _running(WidgetRef ref) {
    final open = ref.watch(orderDashboardProvider).value?.openOrders ?? 0;
    return open == 0 ? null : '${formatNumber(open)} running';
  }

  /// The orders tab may show only some statuses: its number is then not that of all orders.
  static String? _total(WidgetRef ref) {
    if (ref.watch(retailOrderStatusesProvider).isNotEmpty) return null;
    final orders = ref.watch(retailOrdersProvider).value;
    return orders == null || orders.total == 0 ? null : '${formatNumber(orders.total)} in total';
  }

  /// Nothing while the person hides the balance on this phone.
  static String? _balance(WidgetRef ref) {
    final wallet = ref.watch(walletProvider).value;
    final settings = ref.watch(phoneSettingsProvider);
    if (wallet == null || settings == null) return null;
    if (settings.hideBalance && !ref.watch(balanceShownProvider)) return null;
    return moneyText(ref, wallet.available);
  }

  static StateBadge? _unpaid(WidgetRef ref) {
    final open = ref.watch(invoiceCountsProvider).value?.open ?? 0;
    return open == 0 ? null : StateBadge('${formatNumber(open)} unpaid', tone: Tone.warning);
  }
}

/// Leads a customer to the merchant accounts.
class BecomeMerchantCard extends StatelessWidget {
  const BecomeMerchantCard({super.key});

  @override
  Widget build(BuildContext context) {
    final soft = context.colors.stageInkSoft;
    final corners = BorderRadius.circular(22);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Pressable(
        onTap: () => Go.of(context).to(const AppDestination.becomeMerchant()),
        radius: corners,
        child: Stage(
          radius: corners,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(15)),
                child: const AppIcon(LucideIcons.store, size: 24, color: AppColors.onStage),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Become a merchant', style: AppType.subheading),
                    Text('Merchant accounts are opened by our team.', style: AppType.small.copyWith(color: soft)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              AppIcon(LucideIcons.arrowRight, size: 20, color: soft),
            ],
          ),
        ),
      ),
    );
  }
}

/// What can be set for the account. A row stands here only when the account may use its page.
class SettingRows extends ConsumerWidget {
  const SettingRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    if (account == null) return const SizedBox.shrink();
    final telegram = ref.watch(telegramProvider).value;
    return AccountSection(
      title: 'Settings',
      child: RowGroup(
        children: [
          _Row(
            LucideIcons.shieldCheck,
            'Security',
            const AppDestination.security(),
            note: account.twoFactorEnabled ? 'Two-step verification is on' : 'Password, two-step verification',
          ),
          if (account.canSetNotificationPreferences)
            const _Row(
              LucideIcons.bell,
              'Notifications',
              AppDestination.notificationPreferences(),
              note: 'What we email you about',
            ),
          if (account.canSeeApiKeys)
            _Row(
              LucideIcons.keyRound,
              'API keys',
              const AppDestination.apiKeys(),
              note: 'For a Dhru-compatible tool',
              endText: _activeKeys(ref),
            ),
          if (telegram is! TelegramUnavailable)
            _Row(
              LucideIcons.send,
              'Telegram',
              const AppDestination.telegram(),
              note: account.family.isMerchant ? 'Order in a chat' : 'Order results in a chat',
              badge: telegram is TelegramConnected ? const StateBadge('Connected', tone: Tone.success) : null,
              endText: telegram is TelegramStart || telegram is TelegramWaiting ? 'Not connected' : null,
            ),
          const _Row(LucideIcons.lock, 'Privacy and data', AppDestination.privacy(), note: 'Copy or delete my data'),
        ],
      ),
    );
  }

  /// Only when all keys were read: the first page of a longer list would count too few.
  static String? _activeKeys(WidgetRef ref) {
    final keys = ref.watch(apiKeysProvider).value;
    if (keys == null || keys.hasMore) return null;
    final now = ref.read(clockProvider)();
    final active = keys.items.where((key) => key.stateAt(now) == ApiKeyState.active).length;
    return active == 0 ? null : '${formatNumber(active)} active';
  }
}

/// The team, the help centre and the pages of the shop: the legal documents in force first, then what staff wrote.
class HelpRows extends ConsumerWidget {
  const HelpRows({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final config = ref.watch(shopConfigProvider);
    final documents = switch (config.value) {
      final config? => {for (final document in config.legalDocuments) document.type},
      // As in the footer of the website, which has all of them whatever the shop answers.
      null when config.hasError => _documentNames.keys.toSet(),
      null => const <LegalDocumentType>{},
    };
    final pages = ref.watch(sitePagesProvider).value ?? const <SitePageLink>[];
    return AccountSection(
      title: 'Help',
      child: RowGroup(
        children: [
          // Not while the account is only not known yet: it can be that of a merchant.
          if (ref.watch(signedOutProvider))
            const _Row(LucideIcons.store, 'Become a merchant', AppDestination.becomeMerchant()),
          _Row(
            LucideIcons.headset,
            'Support',
            account == null ? const AppDestination.support() : const AppDestination.tickets(),
            badge: ref.watch(unreadTicketsProvider) ? const StateBadge('New reply', tone: Tone.accent) : null,
          ),
          if (ref.watch(helpCenterOnProvider).value ?? false)
            const _Row(LucideIcons.circleQuestionMark, 'Help center', AppDestination.helpCentre()),
          for (final type in LegalDocumentType.values)
            if (documents.contains(type))
              if (_documentNames[type] case (final icon, final title)?) _SitePageRow(icon, title, type.wire),
          for (final page in pages)
            if (page.kind == SitePageKind.page) _SitePageRow(LucideIcons.fileText, page.title, page.slug),
        ],
      ),
    );
  }

  /// The settings of the shop name only the types; the slug of each document is the name of its type.
  static const _documentNames = {
    LegalDocumentType.terms: (LucideIcons.fileText, 'Terms of service'),
    LegalDocumentType.privacy: (LucideIcons.shield, 'Privacy policy'),
    LegalDocumentType.refund: (LucideIcons.rotateCcw, 'Refund policy'),
    LegalDocumentType.cookies: (LucideIcons.info, 'Cookie policy'),
  };
}

class _SitePageRow extends StatelessWidget {
  const _SitePageRow(this.icon, this.title, this.slug);

  final LucideIcon icon;
  final String title;
  final String slug;

  @override
  Widget build(BuildContext context) => _Row(
    icon,
    title,
    AppDestination.sitePage(slug),
    end: AppIcon(LucideIcons.externalLink, size: 17, color: context.colors.inkFaint),
  );
}
