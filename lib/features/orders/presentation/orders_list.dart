import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/new_row.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/presentation/orders_rows.dart';
import 'package:material_ui/material_ui.dart';

/// The body of the tab for every kind of person: its title, what narrows the list, and the list.
class OrdersScroll extends StatelessWidget {
  const OrdersScroll({required this.slivers, super.key, this.action, this.tools, this.onRefresh, this.onMore});

  /// A button beside the bell.
  final Widget? action;

  /// The search and the choice of a status.
  final Widget? tools;
  final List<Widget> slivers;

  /// Null while there is nothing to read again.
  final Future<Failure?> Function()? onRefresh;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final refresh = onRefresh;
    final view = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: TabHeader(
            'Orders',
            end: Row(mainAxisSize: MainAxisSize.min, children: [?action, const AccountBell()]),
          ),
        ),
        if (tools case final tools?)
          // It keeps its text and its focus while the list under it is read again.
          SliverToBoxAdapter(
            key: const ValueKey('tools'),
            child: Padding(padding: const EdgeInsets.fromLTRB(AppPage.side, 4, AppPage.side, 0), child: tools),
          ),
        ...slivers,
        SliverToBoxAdapter(child: SizedBox(height: AppNavigationBar.roomOf(context))),
      ],
    );
    if (refresh == null) return view;
    return PullToRefresh(
      top: MediaQuery.paddingOf(context).top,
      onRefresh: () => refreshOrTell(context, refresh),
      child: LoadsMore(onMore: onMore ?? () {}, child: view),
    );
  }
}

/// The orders of an account, which come page by page.
class PagedOrders extends StatelessWidget {
  const PagedOrders(
    this.list, {
    required this.entries,
    required this.wanted,
    required this.tools,
    required this.noMatch,
    required this.onRefresh,
    required this.onRetry,
    required this.onMore,
    super.key,
    this.action,
  });

  final AsyncValue<PagedState<Object?>> list;

  /// The orders of [list].
  final List<OrderEntry> entries;

  /// What the list was asked for: another wish gives another list, whose rows arrive anew.
  final Object? wanted;
  final Widget? action;
  final Widget tools;

  /// What stands there when a filter left nothing; null while there is no filter, and then there is no order at all.
  final Widget? noMatch;
  final Future<Failure?> Function() onRefresh;

  /// Reads the first page once more after it could not be read.
  final VoidCallback onRetry;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final orders = list.value;
    final empty = orders != null && orders.isEmpty;
    // Without any order there is nothing to search or to filter.
    final bare = empty && noMatch == null;
    return OrdersScroll(
      action: bare ? null : action,
      tools: bare ? null : tools,
      onRefresh: onRefresh,
      onMore: onMore,
      slivers: [
        if (orders == null || empty)
          OrdersInstead(list, top: bare ? 6 : 20, onRetry: onRetry, child: noMatch ?? const NoOrders())
        else ...[
          // Known by its hash and not by its text, which can hold an IMEI.
          OrderGroups(entries, key: ValueKey(wanted.hashCode)),
          SliverToBoxAdapter(child: ListEnd(orders, onMore: onMore)),
        ],
      ],
    );
  }
}

/// A part of the page that is no row, with the page's distance to the sides.
class OrdersPart extends StatelessWidget {
  const OrdersPart({required this.child, super.key, this.top = 0});

  final double top;
  final Widget child;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(padding: EdgeInsets.fromLTRB(AppPage.side, top, AppPage.side, 0), child: child),
  );
}

/// What stands in place of the orders: their grey shapes while they are read, why they could not be read, or [child] when there are
/// none.
class OrdersInstead extends StatelessWidget {
  const OrdersInstead(this.list, {required this.onRetry, required this.child, super.key, this.top = 6});

  final AsyncValue<Object> list;
  final VoidCallback onRetry;

  /// Between a message and what is above it. The grey shapes stand where the orders come.
  final double top;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget message(Widget child) => Padding(
      padding: EdgeInsets.only(top: top),
      child: child,
    );
    return OrdersPart(
      child: Loaded(
        list,
        waiting: const OrderBones(),
        onRetry: onRetry,
        failure: (failure) => message(FailureMessage(failure, onRetry: onRetry)),
        builder: (_) => message(child),
      ),
    );
  }
}

/// The orders in two groups: those that are on their way and those that are over.
///
/// An order that ends while it is on screen stays where it is until its ring has closed, and then slides in under "Finished".
/// One whose end was told already, on its own page, stands there at once.
class OrderGroups extends ConsumerStatefulWidget {
  const OrderGroups(this.orders, {super.key});

  final List<OrderEntry> orders;

  @override
  ConsumerState<OrderGroups> createState() => _OrderGroupsState();
}

class _OrderGroupsState extends ConsumerState<OrderGroups> {
  /// Orders that are over and whose ring still tells it.
  final _closing = <Object>{};

  /// Orders that slide in with the next frame.
  final _new = <Object>{};

  bool _runs(OrderEntry order) => order.status.isOpen || _closing.contains(order.id);

  @override
  void didUpdateWidget(OrderGroups old) {
    super.didUpdateWidget(old);
    final before = {for (final order in old.orders) order.id: order.status};
    final told = ref.read(toldEndsProvider);
    for (final OrderEntry(:id, :status, :endKey) in widget.orders) {
      if (status.isOpen) {
        _closing.remove(id);
        if (before[id]?.isOpen == false) told.forget(endKey);
      } else if ((before[id]?.isOpen ?? false) && !told.has(endKey)) {
        _closing.add(id);
      }
    }
    // What stands above the orders that were known came just now; what stands under them is a later page.
    final came = widget.orders.map((order) => order.id).takeWhile((id) => !before.containsKey(id)).toList();
    if (came.length < widget.orders.length) _slideIn(came);
  }

  void _ended(OrderEntry order) {
    final id = order.id;
    if (!_closing.contains(id)) return;
    ref.read(toldEndsProvider).add(order.endKey);
    setState(() => _closing.remove(id));
    _slideIn([id]);
  }

  /// Only for the next frame: a row that is out of sight then is simply there when it is scrolled into view.
  void _slideIn(Iterable<Object> ids) {
    if (ids.isEmpty) return;
    _new.addAll(ids);
    WidgetsBinding.instance.addPostFrameCallback((_) => _new.clear());
  }

  @override
  Widget build(BuildContext context) {
    final running = widget.orders.where(_runs).toList();
    final finished = widget.orders.where((order) => !_runs(order)).toList();
    final places = {for (final (index, order) in finished.indexed) order.id: index};
    return Arrivals(
      count: finished.length + 2,
      child: SliverMainAxisGroup(
        slivers: [
          _KeepsPlace(
            child: running.isEmpty
                ? const SizedBox(width: double.infinity)
                : Arrival(index: 0, child: _running(running)),
          ),
          if (finished.isNotEmpty) ...[
            const OrdersPart(top: 10, child: Arrival(index: 1, child: SectionTitle('Finished'))),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
              sliver: DecoratedSliver(
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: const BorderRadius.all(FinishedOrderRow.corner),
                  boxShadow: context.colors.cardShadow,
                ),
                sliver: SliverList.builder(
                  itemCount: finished.length,
                  findChildIndexCallback: (key) => places[(key as ValueKey<Object>).value],
                  itemBuilder: (context, index) {
                    final order = finished[index];
                    return Arrival(
                      key: ValueKey(order.id),
                      index: index + 2,
                      child: NewRow(
                        isNew: _new.contains(order.id),
                        child: FinishedOrderRow(order, first: index == 0, last: index == finished.length - 1),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _running(List<OrderEntry> orders) {
    final corners = BorderRadius.circular(22);
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppPage.side, 10, AppPage.side, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Running now'),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: corners,
              boxShadow: dark ? [BoxShadow(color: colors.lineStrong, spreadRadius: 1)] : null,
            ),
            child: Stage(
              radius: corners,
              glowHeight: 110,
              glowStrength: 0.4,
              edge: false,
              child: Column(
                children: [
                  for (final (index, order) in orders.indexed)
                    NewRow(
                      key: ValueKey(order.id),
                      isNew: _new.contains(order.id),
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          border: index == 0 ? null : Border(top: BorderSide(color: colors.stageLine)),
                        ),
                        child: RunningOrderRow(order, onOver: () => _ended(order)),
                      ),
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

/// Lets the list under [child] stay where it is on screen when [child] changes its height out of sight: a later page brings more
/// running orders, or one of them ends.
class _KeepsPlace extends SliverToBoxAdapter {
  const _KeepsPlace({super.child});

  @override
  RenderSliverToBoxAdapter createRenderObject(BuildContext context) => _RenderKeepsPlace();
}

class _RenderKeepsPlace extends RenderSliverToBoxAdapter {
  double? _before;

  @override
  void performLayout() {
    super.performLayout();
    final before = _before;
    final height = _before = child?.size.height ?? 0;
    if (before != null && before != height && constraints.scrollOffset > 0 && constraints.scrollOffset >= before) {
      geometry = SliverGeometry(scrollOffsetCorrection: height - before);
    }
  }
}

/// The orders the buttons above a list tell apart. To the person an order that still waits is on its way too.
enum OrderGroup {
  all('All', {}),
  running('Processing', OrderStatus.inProgress),
  completed('Completed', {OrderStatus.completed}),
  rejected('Rejected', {OrderStatus.rejected});

  const OrderGroup(this.label, this.statuses);

  final String label;
  final Set<OrderStatus> statuses;

  /// The group of exactly these [statuses], or null: the filters of a merchant can also ask for one that has no button.
  static OrderGroup? of(Set<OrderStatus> statuses) => values
      .where((group) => group.statuses.length == statuses.length && group.statuses.containsAll(statuses))
      .firstOrNull;
}

/// The states an order can be asked for beside each other. A choice that is none of them, such as "Pending", marks nothing.
class OrderStatusButtons extends StatelessWidget {
  const OrderStatusButtons(this.statuses, {required this.onChanged, super.key});

  /// What the list is narrowed to; empty for all orders.
  final Set<OrderStatus> statuses;
  final ValueChanged<Set<OrderStatus>> onChanged;

  @override
  Widget build(BuildContext context) => ConnectedButtons<OrderGroup?>(
    label: 'Order status',
    choices: [for (final group in OrderGroup.values) Choice(group, group.label)],
    value: OrderGroup.of(statuses),
    onChanged: (group) => onChanged(group!.statuses),
  );
}

/// No order yet: the way to the first one.
class NoOrders extends StatelessWidget {
  const NoOrders({super.key});

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.listOrdered,
    title: 'No orders yet',
    text: 'Pick a service. You follow the order here until its result is in.',
    actions: [
      AppButton(
        'Browse services',
        kind: ButtonKind.stage,
        onTap: () => Go.of(context).to(const AppDestination.services()),
      ),
    ],
  );
}

/// There are orders, but none of those that were asked for.
class NoMatch extends StatelessWidget {
  const NoMatch({required this.title, required this.text, required this.onClear, super.key});

  final String title;
  final String text;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.searchX,
    title: title,
    text: text,
    actions: [AppButton('Clear filters', kind: ButtonKind.stage, onTap: onClear)],
  );
}
