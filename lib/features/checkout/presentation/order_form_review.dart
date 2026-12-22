import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/pay_handover.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_parts.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

/// The second step: what will be ordered, what it costs, what stays in the wallet, and the Pay button.
class OrderReviewStep extends ConsumerWidget {
  const OrderReviewStep(
    this.form, {
    required this.head,
    required this.slot,
    required this.total,
    required this.payButton,
    required this.onPay,
    super.key,
  });

  final OrderFormOpen form;
  final Widget head;
  final UploadSlot slot;
  final String total;

  /// Gives the place of the button to the page of the placed order.
  final GlobalKey<HandoverSourceState> payButton;

  /// Reads the price again while [OrderFormOpen.reloadFailure] says it is not known.
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final busy = form.isSending || form.isWaiting || form.isReloading || form.placedOrderId != null;
    final asksOwner = ref.watch(phoneSettingsProvider)?.confirmPayments ?? false;
    final stale = form.reloadFailure != null;
    final hint = form.isWaiting
        ? 'Your order is still being processed. You do not need to place it again.'
        : asksOwner && !stale
        ? 'Confirm with your fingerprint or screen lock'
        : null;
    return OrderStepFrame(
      form: form,
      button: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HandoverSource(
            key: payButton,
            child: AppButton(
              stale ? 'Reload price' : 'Pay $total',
              icon: stale ? LucideIcons.refreshCw : (asksOwner ? LucideIcons.fingerprintPattern : null),
              height: 56,
              busy: busy,
              onTap: onPay,
            ),
          ),
          Opening(
            child: hint == null
                ? null
                : Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(top: 9),
                    child: Semantics(
                      liveRegion: form.isWaiting,
                      child: Text(
                        hint,
                        textAlign: TextAlign.center,
                        style: AppType.caption.copyWith(color: colors.inkFaint),
                      ),
                    ),
                  ),
          ),
        ],
      ),
      children: [
        _Ticket(head: head, rows: _rows(ref), total: total),
        const SizedBox(height: 14),
        _WalletCard(form, onAddFunds: busy ? null : () => Go.of(context).to(const AppDestination.addFunds())),
        Opening(child: form.isLowBalance ? const _LowBalance() : null),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AppIcon(LucideIcons.shieldCheck, size: 18, color: colors.success),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'The amount is held when you place the order, and returned if the order is cancelled or rejected.',
                  style: AppType.small.copyWith(color: colors.inkSoft),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _rows(WidgetRef ref) {
    final draft = form.draft;
    final delivery = draft.detail.service.delivery.time;
    final upload = draft.takesFile ? ref.watch(fileUploadProvider(slot)) : null;
    return [
      for (final (:label, :value) in draft.reviewValues) ValueRow(label, value),
      if (upload case UploadDone(:final file)) ValueRow('Input file', file.name),
      if (draft.rule.mode is! SingleQuantity) ...[
        ValueRow('Quantity', formatNumber(draft.quantity)),
        ValueRow('Your price per unit', moneyText(ref, draft.detail.service.price)),
      ],
      if (delivery.isNotEmpty) ValueRow('Delivery time', delivery),
    ];
  }
}

/// The order as a ticket: the service above the notch, what was entered and the total below it.
class _Ticket extends StatelessWidget {
  const _Ticket({required this.head, required this.rows, required this.total});

  final Widget head;
  final List<Widget> rows;
  final String total;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Surface(
      radius: 22,
      child: Column(
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 10), child: head),
          CustomPaint(
            painter: _Notch(page: colors.page, line: colors.lineStrong),
            size: const Size(double.infinity, 18),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: OrderRows([
              ...rows,
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: _AmountRow(
                  'Total',
                  ink: colors.inkSoft,
                  amount: Text(total, style: AppType.total.tabular),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// A name with an amount at its end, which moves under the name when the text is large.
class _AmountRow extends StatelessWidget {
  const _AmountRow(this.name, {required this.amount, required this.ink});

  final String name;
  final Widget amount;
  final Color ink;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        children: [
          Text(name, style: AppType.body.copyWith(color: ink)),
          amount,
        ],
      ),
    ),
  );
}

/// A dashed line between two half circles that are cut out of the card.
class _Notch extends CustomPainter {
  const _Notch({required this.page, required this.line});

  static const _hole = 9.0;
  static const _inset = 20.0;
  static const _dash = 6.0;
  static const _gap = 4.0;

  final Color page;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final edge = Paint()
      ..color = line
      ..style = PaintingStyle.stroke;
    for (final left in [true, false]) {
      final hole = Rect.fromCircle(center: Offset(left ? 0 : size.width, middle), radius: _hole);
      canvas
        // One pixel wider than the card: the outline of the card ends at the hole.
        ..drawOval(hole, Paint()..color = page)
        ..drawArc(hole.deflate(0.5), left ? -1.35 : 1.8, 2.7, false, edge);
    }
    final dash = Paint()
      ..color = line
      ..strokeWidth = 2;
    for (var x = _inset; x < size.width - _inset; x += _dash + _gap) {
      final end = (x + _dash).clamp(0.0, size.width - _inset);
      canvas.drawLine(Offset(x, middle), Offset(end, middle), dash);
    }
  }

  @override
  bool shouldRepaint(_Notch old) => old.page != page || old.line != line;
}

/// What the wallet holds now, what this order takes and what stays.
class _WalletCard extends ConsumerWidget {
  const _WalletCard(this.form, {required this.onAddFunds});

  final OrderFormOpen form;
  final VoidCallback? onAddFunds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final corners = BorderRadius.circular(22);
    final wallet = ref.watch(walletProvider);
    final rows = [
      if (form.available case final available?)
        _AmountRow(
          'Available balance',
          ink: colors.stageInkSoft,
          amount: BalanceText(available, style: AppType.bodyStrong.tabular),
        )
      else if (wallet.hasError)
        _UnknownBalance(onRetry: () => unawaited(refreshOrTell(context, ref.read(walletProvider.notifier).refresh)))
      else
        _AmountRow('Available balance', ink: colors.stageInkSoft, amount: const _AmountBone()),
      _AmountRow(
        'This order',
        ink: colors.stageInkSoft,
        amount: Text(moneyText(ref, -form.draft.total), style: AppType.bodyStrong.tabular),
      ),
      if (form.afterOrder case final after?)
        _AmountRow(
          'Balance after the order',
          ink: colors.stageInkSoft,
          amount: BalanceText(after, style: AppType.heading.tabular.copyWith(fontWeight: FontWeight.w800)),
        )
      else if (!wallet.hasError)
        _AmountRow('Balance after the order', ink: colors.stageInkSoft, amount: const _AmountBone()),
    ];
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(color: colors.stageLine),
      ),
      child: Stage(
        radius: corners,
        glowHeight: 120,
        glowStrength: 0.36,
        edge: false,
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(12)),
                  child: const AppIcon(LucideIcons.wallet, size: 20, color: AppColors.onStage),
                ),
                const SizedBox(width: 10),
                const Expanded(child: Text('Paid from your wallet', style: AppType.subheading)),
                const SizedBox(width: 8),
                LinkButton('Add funds', color: AppColors.dark.accentInk, onTap: onAddFunds),
              ],
            ),
            const SizedBox(height: 5),
            for (final (index, row) in rows.indexed)
              Container(
                constraints: BoxConstraints(minHeight: index == 0 ? 40 : (index == rows.length - 1 ? 47 : 41)),
                decoration: index == 0
                    ? null
                    : const BoxDecoration(
                        border: Border(top: BorderSide(color: AppColors.stageQuiet)),
                      ),
                child: row,
              ),
          ],
        ),
      ),
    );
  }
}

/// The place of an amount while the wallet is read, on the dark card.
class _AmountBone extends StatelessWidget {
  const _AmountBone();

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading',
    child: Container(
      width: 72,
      height: 14,
      decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(7)),
    ),
  );
}

/// The order can be placed all the same: the shop knows the balance.
class _UnknownBalance extends StatelessWidget {
  const _UnknownBalance({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          'Your balance could not be read.',
          style: AppType.body.copyWith(color: context.colors.stageInkSoft),
        ),
      ),
      const SizedBox(width: 12),
      LinkButton('Try again', color: AppColors.dark.accentInk, onTap: onRetry),
    ],
  );
}

class _LowBalance extends StatelessWidget {
  const _LowBalance();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: colors.warningSoft, borderRadius: BorderRadius.circular(16)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AppIcon(LucideIcons.triangleAlert, size: 18, color: colors.warning),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Your available balance is lower than this total.',
                  style: AppType.smallStrong.copyWith(color: colors.warning),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
