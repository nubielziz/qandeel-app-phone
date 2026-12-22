import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/days_sheet.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/new_row.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/application/orders_scope.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_rows.dart';

/// Every movement of the balance, newest first, on a card for each day. A sliver: only what is in view is built.
class WalletStatement extends ConsumerWidget {
  const WalletStatement(this.family, {super.key});

  final AccountFamily family;

  static Future<void> _chooseDays(BuildContext context, WidgetRef ref, StatementRange range) async {
    final controller = ref.read(statementRangeProvider.notifier);
    final days = await showDaysSheet(context, (from: range.from, to: range.to));
    // Never refused: the days of the sheet are always in order.
    if (days != null) controller.choose(from: days.from, to: days.to);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statement = ref.watch(statementProvider);
    final range = family.isMerchant ? const StatementRange.all() : ref.watch(statementRangeProvider);
    final narrowed = range != const StatementRange.all();
    final nothing = !narrowed && (statement.value?.isEmpty ?? false);
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: WalletSectionTitle(
            'Account statement',
            end: nothing
                ? null
                : family.isMerchant
                ? const _Download()
                : AppIconButton(
                    LucideIcons.calendar,
                    label: 'Choose the days',
                    size: 21,
                    color: context.colors.accentInk,
                    onTap: () => _chooseDays(context, ref, range),
                  ),
          ),
        ),
        if (narrowed) SliverToBoxAdapter(child: _Narrowed(range)),
        if (statement.value case final list? when !list.isEmpty)
          Arrivals(key: ValueKey(range), count: list.items.length, child: _Days(family, list))
        else
          SliverToBoxAdapter(
            child: Loaded(
              statement,
              waiting: const _Bones(),
              onRetry: () => ref.invalidate(statementProvider),
              failure: (failure) => WalletPartMessage.failure(
                failure,
                title: 'We could not load the statement',
                onRetry: () => ref.invalidate(statementProvider),
              ),
              builder: (_) => narrowed
                  ? const WalletPartMessage(
                      icon: LucideIcons.calendar,
                      title: 'Nothing in this period',
                      text: 'Try other dates, or clear them to see every transaction.',
                    )
                  : WalletPartMessage(
                      icon: LucideIcons.receipt,
                      title: 'No transactions yet',
                      text: family.isMerchant
                          ? 'Deposits, order charges and refunds appear here.'
                          : 'Top-ups, order payments and refunds appear here.',
                    ),
            ),
          ),
      ],
    );
  }
}

/// The grey shapes of the first day.
class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 2, AppPage.side, 0),
    child: Breathing(
      label: 'Loading your statement',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: context.lineOf(AppType.smallStrong),
            child: const Align(alignment: Alignment.centerLeft, child: Bone(width: 48)),
          ),
          const SizedBox(height: 8),
          const RowBones(count: 5),
        ],
      ),
    ),
  );
}

/// The days the statement is narrowed to, and the way back to all of them.
class _Narrowed extends ConsumerWidget {
  const _Narrowed(this.range);

  final StatementRange range;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 0, 8, 0),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              daysText((from: range.from, to: range.to)),
              style: AppType.smallMedium.copyWith(color: context.colors.inkSoft),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: LinkButton('Clear dates', onTap: ref.read(statementRangeProvider.notifier).choose),
        ),
      ],
    ),
  );
}

/// Saves the whole statement of a merchant as a file. CSV is the only format the shop writes.
class _Download extends ConsumerWidget {
  const _Download();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(statementExportProvider.select((export) => export.isRunning));
    final ink = context.colors.accentInk;
    return Pressable(
      onTap: () => unawaited(
        downloadAndSave(
          context,
          ref,
          download: ref.read(statementExportProvider.notifier).export,
          failure: () => ref.read(statementExportProvider).failure,
        ),
      ),
      busy: busy,
      label: busy ? 'Preparing the statement' : 'Download statement (CSV)',
      radius: BorderRadius.circular(24),
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: busy ? OrbitSpinner(size: 24, color: ink) : AppIcon(LucideIcons.download, size: 21, color: ink),
        ),
      ),
    );
  }
}

class _Days extends ConsumerStatefulWidget {
  const _Days(this.family, this.list);

  final AccountFamily family;
  final PagedState<StatementLine> list;

  @override
  ConsumerState<_Days> createState() => _DaysState();
}

class _DaysState extends ConsumerState<_Days> {
  /// Lines that slide in with the next frame.
  final Set<int> _new = {};

  @override
  void didUpdateWidget(_Days old) {
    super.didUpdateWidget(old);
    if (identical(old.list, widget.list)) return;
    final known = {for (final line in old.list.items) line.id};
    final came = widget.list.items.map((line) => line.id).takeWhile((id) => !known.contains(id)).toList();
    // Without a line that was there before, it is another list.
    if (came.isEmpty || came.length == widget.list.items.length) return;
    _new.addAll(came);
    // One that is out of sight then is simply there when it is scrolled into view.
    WidgetsBinding.instance.addPostFrameCallback((_) => _new.clear());
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.list.items;
    final now = ref.read(clockProvider)();
    String? dayAt(int index) => index < 0 || index >= lines.length ? null : dayWord(lines[index].createdAt, now: now);
    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppPage.side),
          // One list for all days: a sliver for each of them would build its first line however far away it is.
          sliver: SliverList.builder(
            itemCount: lines.length,
            findChildIndexCallback: (key) => switch (lines.indexWhere((line) => ValueKey(line.id) == key)) {
              -1 => null,
              final index => index,
            },
            itemBuilder: (context, index) {
              final line = lines[index];
              final day = dayAt(index)!;
              final opensDay = day != dayAt(index - 1);
              return Column(
                key: ValueKey(line.id),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (opensDay) _DayTitle(day, first: index == 0),
                  CardRow(
                    // Stays itself when a newer line takes the title of the day.
                    key: ValueKey(line.id),
                    first: opensDay,
                    last: day != dayAt(index + 1),
                    child: Arrival(
                      index: index,
                      child: NewRow(isNew: _new.contains(line.id), child: _Line(widget.family, line)),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        SliverToBoxAdapter(child: ListEnd(widget.list, onMore: ref.read(statementProvider.notifier).loadMore)),
      ],
    );
  }
}

class _DayTitle extends StatelessWidget {
  const _DayTitle(this.day, {required this.first});

  final String day;

  /// Whether it stands right under the title of the statement.
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 2 : 14, bottom: 8),
    child: Heading(Text(day, style: AppType.smallStrong.copyWith(color: context.colors.inkFaint))),
  );
}

class _Line extends ConsumerStatefulWidget {
  const _Line(this.family, this.line);

  final AccountFamily family;
  final StatementLine line;

  @override
  ConsumerState<_Line> createState() => _LineState();
}

class _LineState extends ConsumerState<_Line> {
  /// How many orders are read at once while the one of the line is looked for.
  static const _orders = 200;

  final _reads = RequestCancellation();
  bool _opening = false;

  @override
  void dispose() {
    _reads.cancel();
    super.dispose();
  }

  /// The line knows the number of its order, but the page of an order opens with its token: the account's orders know both.
  Future<String?> _tokenOf(int id) async {
    final repository = ref.read(ordersRepositoryProvider);
    var start = 0;
    while (true) {
      final page = await repository.retailOrders(const {}, start: start, limit: _orders, cancellation: _reads);
      if (page.items.where((order) => order.id == id).firstOrNull case final order?) return order.trackingToken;
      start += page.items.length;
      if (page.items.isEmpty || start >= page.total) return null;
    }
  }

  Future<void> _open(int id) async {
    final routes = Go.of(context);
    final notices = NoticeHost.of(context);
    // Whoever went on to another page meanwhile is left alone there.
    bool isHere() => mounted && (ModalRoute.of(context)?.isCurrent ?? true);
    setState(() => _opening = true);
    try {
      final token = await _tokenOf(id);
      if (!isHere()) return;
      token == null ? notices.problem('This order has no page of its own.') : routes.to(AppDestination.order(token));
    } on Failure catch (failure) {
      if (!isHere()) return;
      notices.problem(failureText(failure));
      Haptics.refusal();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final StatementLine(:kind, :memo, :amount, :balanceAfter, :createdAt, :orderId, :orderName) = widget.line;
    final colors = context.colors;
    final (icon, tone) = _lookOf(kind);
    final row = MoneyRow(
      leading: _opening ? OrbitSpinner(size: 38, color: colors.accentInk) : IconTile(icon, tone: tone, size: 38),
      title: statementKindName(widget.family, kind),
      note: switch ((memo, orderName)) {
        (final memo?, _) when memo.isNotEmpty => memo,
        (_, final order?) => 'Order $order',
        _ => formatDateTime(createdAt),
      },
      amount: moneyText(ref, amount, signed: true),
      received: amount.isPositive,
      // It is the balance too.
      under: hidesBalance(ref) ? null : _After(moneyText(ref, balanceAfter)),
    );
    // Only a customer's line names its order.
    if (orderId == null || widget.family.isMerchant) return MergeSemantics(child: row);
    return Pressable(
      onTap: () => unawaited(_open(orderId)),
      row: true,
      busy: _opening,
      radius: BorderRadius.circular(12),
      child: row,
    );
  }

  static (LucideIcon, Tone?) _lookOf(String kind) => switch (kind) {
    'deposit' => (LucideIcons.arrowDownLeft, Tone.success),
    'refund' || 'order_release' => (LucideIcons.rotateCcw, Tone.success),
    'order_hold' || 'b2c_payment' => (LucideIcons.shoppingCart, null),
    'withdrawal' => (LucideIcons.arrowUpLeft, null),
    'commission' => (LucideIcons.badgeDollarSign, null),
    'adjustment' => (LucideIcons.slidersHorizontal, null),
    'fee' => (LucideIcons.receipt, null),
    'chargeback' => (LucideIcons.triangleAlert, Tone.warning),
    'wallet_transfer' => (LucideIcons.arrowUpDown, null),
    _ => (LucideIcons.wallet, null),
  };
}

/// The balance after a line.
class _After extends StatelessWidget {
  const _After(this.amount);

  final String amount;

  @override
  Widget build(BuildContext context) => Text(
    amount,
    semanticsLabel: 'Balance after: $amount',
    style: AppType.caption.tabular.copyWith(height: 19 / 12, color: context.colors.inkFaint),
  );
}
