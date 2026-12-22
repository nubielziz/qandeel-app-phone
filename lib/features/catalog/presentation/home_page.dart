import 'dart:async';

import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/home_controllers.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/presentation/home_head.dart';
import 'package:imei_hub/features/catalog/presentation/home_orders.dart';
import 'package:imei_hub/features/catalog/presentation/home_parts.dart';
import 'package:imei_hub/features/catalog/presentation/home_sections.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

/// The Home tab: the balance and the running orders on a dark head, the search box, and what the shop shows to everybody.
///
/// The head shrinks into a bar that stays while the page scrolls. Each part loads for itself, and one that is empty or fails is
/// simply not there.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final HomeStage _stage = HomeStage();

  @override
  void dispose() {
    _stage.dispose();
    super.dispose();
  }

  Future<Failure?> _readAgain() async {
    final account = ref.read(accountProvider);
    unawaited(ref.read(ownPricesProvider.notifier).refresh());
    unawaited(ref.read(checkoutOfferProvider.notifier).refresh());
    final failures = await Future.wait([
      ref.read(shopConfigProvider.notifier).refresh(),
      ref.read(homeBannersProvider.notifier).refresh(),
      ref.read(catalogCategoriesProvider.notifier).refresh(),
      ref.read(homeSectionsProvider.notifier).refresh(),
      if (account != null) ...[ref.read(walletProvider.notifier).refresh(), refreshHomeOrders(ref, account.family)],
    ]);
    return failures.nonNulls.firstOrNull;
  }

  Future<void> _refresh() => refreshOrTell(context, _readAgain);

  bool _onPage(Notification note, {required double bar}) {
    if (note
        case ScrollUpdateNotification(:final metrics, depth: 0) || ScrollMetricsNotification(:final metrics, depth: 0)
        when metrics.axis == Axis.vertical) {
      _stage.follow(metrics, bar: bar);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final bar = HomeStage.barOf(context);
    // Watched here as well, so that what was read stays while its part is scrolled out of sight.
    ref.listen(checkoutOfferProvider, (_, _) {});
    final sections = ref.watch(homeSectionsProvider);
    final parts = [
      ref.watch(shopConfigProvider),
      ref.watch(homeBannersProvider),
      ref.watch(topCategoriesProvider),
      sections,
    ];
    final others = [ref.watch(homeOrdersProvider), if (ref.watch(accountProvider) != null) ref.watch(walletProvider)];
    // Nothing of the shop could be read.
    final lost = parts.every((part) => part.hasError && !part.hasValue);
    final offline = [...parts, ...others].any((part) => part.error is NetworkFailure && !part.hasValue);

    final shown = sections.value ?? const [];
    final content = <Widget>[
      HomeHead(_stage),
      const HomeCheckout(),
      if (lost)
        Padding(
          padding: const EdgeInsets.fromLTRB(AppPage.side, 16, AppPage.side, 0),
          child: FailureMessage(parts.first.error!, onRetry: _refresh),
        )
      else ...[
        if (offline)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPage.side, 16, AppPage.side, 0),
            child: OfflineBanner(note: 'Some of this page is missing', onRetry: _refresh),
          )
        else
          const SizedBox.shrink(),
        const HomeTypes(),
        const HomeBanners(),
        const HomeCategories(),
        LoadingSwap(
          ready: sections.hasValue || sections.hasError,
          waiting: const HomeSectionBones(),
          child: shown.isEmpty ? const SizedBox.shrink() : HomeSectionView(shown.first),
        ),
        ...shown.skip(1).map(HomeSectionView.new),
      ],
      SizedBox(height: AppNavigationBar.roomOf(context)),
    ];
    return NotificationListener<Notification>(
      onNotification: (note) => _onPage(note, bar: bar),
      child: Stack(
        children: [
          Semantics(
            container: true,
            explicitChildNodes: true,
            sortKey: const OrdinalSortKey(1),
            child: PullToRefresh(
              top: bar,
              onStage: true,
              onRefresh: _refresh,
              child: ListView.builder(
                padding: EdgeInsets.zero,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: content.length,
                itemBuilder: (_, index) => content[index],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            // Painted over the page, but read before it.
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              sortKey: const OrdinalSortKey(0),
              child: HomeBar(_stage),
            ),
          ),
        ],
      ),
    );
  }
}
