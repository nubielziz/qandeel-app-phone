import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/new_row.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/invoices/presentation/invoices_row.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The invoices of a merchant, narrowed to one state, and the way to add funds.
class InvoicesPage extends ConsumerWidget {
  const InvoicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    // Signed out in the middle: the app leaves the page.
    if (account == null) return const AppPage(child: SizedBox.shrink());
    if (!account.canUseInvoices) return const _NoInvoicesHere();
    return AppPage(
      bar: const TopBar('Invoices'),
      bottom: BottomBar(
        child: AppButton(
          'Add funds',
          icon: LucideIcons.plus,
          onTap: () => Go.of(context).to(const AppDestination.addFunds()),
        ),
      ),
      child: const Column(
        children: [
          Padding(padding: EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 0), child: _StatusChoice()),
          Expanded(child: _Invoices()),
        ],
      ),
    );
  }
}

class _StatusChoice extends ConsumerWidget {
  const _StatusChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(invoiceCountsProvider).value;
    return ConnectedButtons<InvoiceStatus?>(
      label: 'Invoice status',
      value: ref.watch(invoiceFilterProvider).status,
      onChanged: (status) => ref.read(invoiceFilterProvider.notifier).choose(InvoiceFilter(status: status)),
      choices: [
        const Choice(null, 'All'),
        Choice(InvoiceStatus.open, 'Unpaid', count: _countOf(counts?.open)),
        Choice(InvoiceStatus.paid, 'Paid', count: _countOf(counts?.paid)),
        Choice(InvoiceStatus.voided, 'Void', count: _countOf(counts?.voided)),
      ],
    );
  }

  static String? _countOf(int? invoices) => invoices == null || invoices == 0 ? null : formatNumber(invoices);
}

class _Invoices extends ConsumerWidget {
  const _Invoices();

  static const _padding = EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, AppPage.side);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void more() => ref.read(invoicesProvider.notifier).loadMore();
    void retry() => ref
      ..invalidate(invoicesProvider)
      ..invalidate(invoiceCountsProvider);
    final invoices = ref.watch(invoicesProvider);
    final status = ref.watch(invoiceFilterProvider).status;
    return PullToRefresh(
      onRefresh: () => refreshOrTell(context, () => _readAgain(ref)),
      child: LoadsMore(
        // After a failure the button at the end asks again, and not every move of the list.
        onMore: invoices.value?.loadMoreFailure == null ? more : () {},
        child: Loaded(
          invoices,
          waiting: const SingleChildScrollView(
            physics: NeverScrollableScrollPhysics(),
            padding: _padding,
            child: InvoicesBones(),
          ),
          onRetry: retry,
          failure: (failure) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: _padding,
            child: FailureMessage(failure, onRetry: retry),
          ),
          builder: (list) => list.items.isEmpty
              ? SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: _padding,
                  child: _Empty(status),
                )
              : _List(list, key: ValueKey(status), onMore: more),
        ),
      ),
    );
  }

  /// Reads the list and the numbers on the buttons. Only the list is worth a word when it fails.
  static Future<Failure?> _readAgain(WidgetRef ref) async {
    final counts = ref.read(invoiceCountsProvider.notifier).refresh();
    final failure = await ref.read(invoicesProvider.notifier).refresh();
    await counts;
    return failure;
  }
}

/// The rows on one card, built only as far as they are seen.
class _List extends StatefulWidget {
  const _List(this.list, {required this.onMore, super.key});

  final PagedState<Invoice> list;
  final VoidCallback onMore;

  @override
  State<_List> createState() => _ListState();
}

class _ListState extends State<_List> {
  static const _corner = Radius.circular(20);

  /// The invoices that came just now. Only for the next frame: a row that is out of sight then is simply there later.
  final _new = <int>{};

  @override
  void didUpdateWidget(_List old) {
    super.didUpdateWidget(old);
    final known = {for (final invoice in old.list.items) invoice.id};
    final ids = [for (final invoice in widget.list.items) invoice.id];
    // What stands above the known ones is new; what stands under them is a later page.
    final came = ids.takeWhile((id) => !known.contains(id)).toList();
    if (came.isEmpty || came.length == ids.length) return;
    _new.addAll(came);
    WidgetsBinding.instance.addPostFrameCallback((_) => _new.clear());
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final items = widget.list.items;
    return Arrivals(
      count: items.length,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: _Invoices._padding.copyWith(bottom: 0),
            sliver: DecoratedSliver(
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: const BorderRadius.all(_corner),
                boxShadow: colors.cardShadow,
              ),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => ColoredBox(color: colors.line, child: const SizedBox(height: 1)),
                itemBuilder: (context, index) {
                  final corners = BorderRadius.vertical(
                    top: index == 0 ? _corner : Radius.zero,
                    bottom: index == items.length - 1 ? _corner : Radius.zero,
                  );
                  final invoice = items[index];
                  return CustomPaint(
                    key: ValueKey(invoice.id),
                    foregroundPainter: index == 0 ? TopLight(corners, colors.sheen) : null,
                    child: ClipRRect(
                      borderRadius: corners,
                      child: NewRow(
                        isNew: _new.contains(invoice.id),
                        child: Arrival(index: index, child: InvoiceRow(invoice)),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppPage.side, 0, AppPage.side, AppPage.side),
              child: ListEnd(widget.list, onMore: widget.onMore),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends ConsumerWidget {
  const _Empty(this.status);

  /// Null for the list of all invoices.
  final InvoiceStatus? status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (title, text) = switch (status) {
      InvoiceStatus.open => ('Nothing to pay', 'Invoices that wait for a payment appear here.'),
      InvoiceStatus.paid => ('No paid invoices', 'Invoices appear here once they are paid.'),
      InvoiceStatus.voided => ('No void invoices', 'Invoices that no longer need a payment appear here.'),
      InvoiceStatus.unknown || null => ('No invoices yet', 'Top-ups and billing records appear here.'),
    };
    return StageMessage(
      icon: status == InvoiceStatus.open ? LucideIcons.circleCheck : LucideIcons.fileText,
      title: title,
      text: text,
      actions: [
        if (status != null)
          AppButton(
            'Show all invoices',
            kind: ButtonKind.stage,
            onTap: () => ref.read(invoiceFilterProvider.notifier).choose(const InvoiceFilter()),
          ),
      ],
    );
  }
}

/// For a customer, whose payments are in the wallet; an old link can still lead here.
class _NoInvoicesHere extends StatelessWidget {
  const _NoInvoicesHere();

  @override
  Widget build(BuildContext context) => AppPage(
    bar: const TopBar('Invoices'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppPage.side, 8, AppPage.side, AppPage.side),
      child: StageMessage(
        icon: LucideIcons.fileText,
        title: 'No invoices for this account',
        text: 'Invoices are for merchant accounts. Your top-ups and payments are in your wallet.',
        actions: [
          AppButton(
            'Open wallet',
            kind: ButtonKind.stage,
            onTap: () => Go.of(context).to(const AppDestination.wallet(), replace: true),
          ),
        ],
      ),
    ),
  );
}
