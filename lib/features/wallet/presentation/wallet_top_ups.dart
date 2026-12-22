import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_rows.dart';
import 'package:material_ui/material_ui.dart';

/// The newest top-ups of a customer on the wallet itself, with a way to all of them.
class LatestTopUps extends ConsumerWidget {
  const LatestTopUps({super.key});

  static const _shown = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topUps = ref.watch(latestTopUpsProvider);
    final all = topUps.value ?? const [];
    final canAdd = ref.watch(walletCapabilitiesProvider.select((allows) => allows?.canAddFunds ?? true));
    // No top-up, and none can be made: nothing to say.
    if (topUps.hasValue && all.isEmpty && !canAdd) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WalletSectionTitle(
          'Top-ups',
          end: all.length <= _shown
              ? null
              : Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LinkButton(
                    'All',
                    icon: LucideIcons.chevronRight,
                    onTap: () =>
                        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const WalletTopUpsPage())),
                  ),
                ),
        ),
        Loaded(
          topUps,
          waiting: const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppPage.side),
            child: Breathing(
              label: 'Loading your top-ups',
              child: RowBones(count: _shown),
            ),
          ),
          onRetry: () => ref.invalidate(latestTopUpsProvider),
          failure: (failure) => WalletPartMessage.failure(
            failure,
            title: 'We could not load your top-ups',
            onRetry: () => ref.invalidate(latestTopUpsProvider),
          ),
          builder: (topUps) => topUps.isEmpty
              ? const WalletPartMessage(
                  icon: LucideIcons.landmark,
                  title: 'No top-ups yet',
                  text: 'Funds you add appear here, with their status.',
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
                  child: RowGroup(
                    children: [for (final topUp in topUps.take(_shown)) _TopUpRow(topUp, key: ValueKey(topUp.id))],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Every top-up, page by page.
class WalletTopUpsPage extends ConsumerWidget {
  const WalletTopUpsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topUps = ref.watch(topUpsProvider);
    final controller = ref.read(topUpsProvider.notifier);
    return AppPage(
      bar: const TopBar('Top-ups'),
      child: PullToRefresh(
        onRefresh: () => refreshOrTell(context, controller.refresh),
        child: LoadsMore(
          onMore: controller.loadMore,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: 6)),
              if (topUps.value case final list? when !list.isEmpty)
                Arrivals(
                  count: list.items.length,
                  child: _List(list, onMore: controller.loadMore),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
                  sliver: SliverToBoxAdapter(
                    child: Loaded(
                      topUps,
                      waiting: const Breathing(label: 'Loading your top-ups', child: RowBones(count: 8)),
                      onRetry: () => ref.invalidate(topUpsProvider),
                      builder: (_) => const _NoTopUps(),
                    ),
                  ),
                ),
              SliverToBoxAdapter(child: SizedBox(height: MediaQuery.viewPaddingOf(context).bottom + 16)),
            ],
          ),
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List(this.list, {required this.onMore});

  final PagedState<TopUp> list;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
        sliver: SliverList.builder(
          itemCount: list.items.length,
          itemBuilder: (context, index) => CardRow(
            key: ValueKey(list.items[index].id),
            first: index == 0,
            last: index == list.items.length - 1,
            child: Arrival(index: index, child: _TopUpRow(list.items[index])),
          ),
        ),
      ),
      SliverToBoxAdapter(child: ListEnd(list, onMore: onMore)),
    ],
  );
}

class _NoTopUps extends ConsumerWidget {
  const _NoTopUps();

  @override
  Widget build(BuildContext context, WidgetRef ref) => StageMessage(
    icon: LucideIcons.landmark,
    title: 'No top-ups yet',
    text: 'Funds you add appear here, with their status.',
    actions: [
      if (ref.watch(walletCapabilitiesProvider)?.canAddFunds ?? false)
        AppButton(
          'Add funds',
          icon: LucideIcons.plus,
          kind: ButtonKind.stage,
          onTap: () => Go.of(context).to(const AppDestination.addFunds()),
        ),
    ],
  );
}

class _TopUpRow extends ConsumerWidget {
  const _TopUpRow(this.topUp, {super.key});

  final TopUp topUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TopUp(:method, :status) = topUp;
    final badge = switch (status) {
      TopUpStatus.awaitingPayment => const StateBadge('Awaiting payment', tone: Tone.warning, icon: LucideIcons.clock),
      TopUpStatus.inReview => const StateBadge('In review', tone: Tone.accent, icon: LucideIcons.hourglass),
      TopUpStatus.credited => const StateBadge('Credited', tone: Tone.success, icon: LucideIcons.circleCheck),
      TopUpStatus.rejected => const StateBadge('Rejected', tone: Tone.danger, icon: LucideIcons.circleX),
      TopUpStatus.cancelled => const StateBadge('Cancelled', icon: LucideIcons.ban),
      TopUpStatus.unknown => null,
    };
    return Pressable(
      onTap: () => Go.of(context).to(AppDestination.topUp(topUp.id)),
      row: true,
      radius: BorderRadius.circular(12),
      child: MoneyRow(
        minHeight: 74,
        minWidth: 340,
        leading: IconTile(switch (method.type) {
          MethodType.bank => LucideIcons.landmark,
          MethodType.usdt => LucideIcons.coins,
          MethodType.wise => LucideIcons.banknote,
          MethodType.card || MethodType.unknown => LucideIcons.creditCard,
        }, size: 38),
        title: topUp.number,
        note: '${dayWord(topUp.createdAt, now: ref.read(clockProvider)())}, ${method.name}',
        amount: moneyText(ref, topUp.amount),
        under: badge == null ? null : Padding(padding: const EdgeInsets.only(top: 4), child: badge),
      ),
    );
  }
}
