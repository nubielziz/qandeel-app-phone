import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/features/account/application/api_keys_controller.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/account/presentation/api_keys_cards.dart';
import 'package:imei_hub/features/account/presentation/profile_parts.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

/// The API keys of a merchant. The team makes, changes and revokes them, so this page shows them and leads to the team.
class ApiKeysPage extends ConsumerWidget {
  const ApiKeysPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(accountProvider)) {
    null => const AppPage(bar: TopBar('API keys'), child: SizedBox.shrink()),
    final account when account.canSeeApiKeys => _Keys(account),
    _ => const _NotForThisAccount(),
  };
}

class _Keys extends ConsumerWidget {
  const _Keys(this.account);

  final AccountProfile account;

  /// A chat with the team that names the account, else the support.
  Future<void> _contact(BuildContext context, WidgetRef ref) async {
    final routes = Go.of(context);
    final launcher = ref.read(externalLauncherProvider);
    final number = ref.read(merchantWhatsAppProvider);
    final message = 'Hello, I need help with the API keys of my account ${account.username}.';
    if (number == null || !await launcher.openOutside(number.chatLink(message))) {
      routes.to(const AppDestination.support());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final keys = ref.read(apiKeysProvider.notifier);
    return AppPage(
      bar: const TopBar('API keys'),
      bottom: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppButton('Contact us', icon: LucideIcons.messageCircle, onTap: () => _contact(context, ref)),
            const SizedBox(height: 9),
            Text(
              'Our team creates your keys, and changes or revokes them when you ask.',
              textAlign: TextAlign.center,
              style: AppType.caption.copyWith(color: colors.inkFaint),
            ),
          ],
        ),
      ),
      child: LoadsMore(
        onMore: keys.loadMore,
        child: PullToRefresh(
          onRefresh: () => refreshOrTell(context, keys.refresh),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 27),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 16),
                  child: Text(
                    'A key lets a Dhru-compatible tool place orders on your account without your password.',
                    style: AppType.body.copyWith(color: colors.inkSoft),
                  ),
                ),
                Loaded(
                  ref.watch(apiKeysProvider),
                  waiting: const ApiKeyBones(),
                  onRetry: () => ref.invalidate(apiKeysProvider),
                  builder: (list) => list.isEmpty
                      ? const StageMessage(
                          icon: LucideIcons.keyRound,
                          title: 'No API keys yet',
                          text: 'Our team creates API keys. Contact us to get a key for your Dhru-compatible tool.',
                        )
                      : _List(list, username: account.username, onMore: keys.loadMore),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The keys, those that were revoked last, and how to use one.
class _List extends ConsumerWidget {
  const _List(this.list, {required this.username, required this.onMore});

  final PagedState<ApiKey> list;
  final String username;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    bool isRevoked(ApiKey key) => key.stateAt(now) == ApiKeyState.revoked;
    final keys = [...list.items.where((key) => !isRevoked(key)), ...list.items.where(isRevoked)];
    return Arrivals(
      count: keys.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, key) in keys.indexed)
            Arrival(
              key: ValueKey(key.id),
              index: index,
              child: Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
                child: isRevoked(key) ? RevokedKeyRow(key) : ApiKeyCard(key, state: key.stateAt(now)),
              ),
            ),
          if (list.hasMore) ListEnd(list, onMore: onMore),
          const SizedBox(height: 26),
          const PartTitle('Using your key', note: 'Use your username and the key as the access key.'),
          DetailsCard(
            rowHeight: 62,
            rows: [
              _Setting('username', username, copy: () => copyText(context, ref, username, done: 'Username copied')),
              const _Setting('apiaccesskey', '<your key>'),
            ],
          ),
          const SizedBox(height: 14),
          const _Caution(),
        ],
      ),
    );
  }
}

/// One value that the person types into the other tool, under the name it has there.
class _Setting extends StatelessWidget {
  const _Setting(this.name, this.value, {this.copy});

  final String name;
  final String value;
  final VoidCallback? copy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: AppType.small.copyWith(color: colors.inkSoft)),
                  Text(value, style: AppType.bodyStrong.tabular),
                ],
              ),
            ),
          ),
        ),
        if (copy case final copy?)
          Transform.translate(
            // The icon, not its target, stands on the line of the card's content.
            offset: const Offset(12, 0),
            child: AppIconButton(LucideIcons.copy, label: 'Copy $name', size: 19, color: colors.accentInk, onTap: copy),
          ),
      ],
    );
  }
}

/// What a key can do in the wrong hands.
class _Caution extends StatelessWidget {
  const _Caution();

  @override
  Widget build(BuildContext context) {
    final (ground, ink) = Tone.warning.of(context.colors);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(18)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AppIcon(LucideIcons.triangleAlert, size: 19, color: ink),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text.rich(
              const TextSpan(
                children: [
                  TextSpan(
                    text: 'Keep keys secret.',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text:
                        ' Anyone with a key can place orders on your account. If a key may have leaked, contact us at once '
                        'and we will revoke it.',
                  ),
                ],
              ),
              style: AppType.small.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// A link can lead a customer here, whose account has no keys.
class _NotForThisAccount extends StatelessWidget {
  const _NotForThisAccount();

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar('API keys'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 24),
      child: StageMessage(
        icon: LucideIcons.keyRound,
        title: 'For merchant accounts',
        text: failureText(const ApiFailure(status: 403, code: ApiCodes.rankNotAllowed)),
      ),
    ),
  );
}
