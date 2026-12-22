import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/checkout/presentation/purchase_parts.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/domain/order_refusal.dart';

/// Around the cards of both steps.
const orderStepPadding = EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, 20);

/// Why the order was not placed, and what helps. That an earlier send of it may have worked is told until the API answers one.
Refusal orderRefusal(BuildContext context, WidgetRef ref, OrderFormOpen form) {
  final refusal = form.refusal;
  final changed = switch (refusal) {
    PriceChanged(:final listed, :final current) =>
      'The price changed from ${moneyText(ref, listed)} to ${moneyText(ref, current)}.',
    _ => null,
  };
  LinkButton lead(String label, AppDestination destination) =>
      LinkButton(label, onTap: () => Go.of(context).to(destination));
  LinkButton toOrders() => lead('View your orders', const AppDestination.orders());
  final (sentence, reference, action) = switch (form) {
    OrderFormOpen(:final reloadFailure?) => (
      [
        ?changed,
        reloadFailure is ApiFailure && reloadFailure.status == 404
            ? 'This service is temporarily unavailable.'
            : failureText(reloadFailure),
      ].join(' '),
      failureReference(reloadFailure),
      null,
    ),
    _ => switch (refusal) {
      null => (null, null, null),
      PriceChanged() => ('$changed Check the new total, then place the order again.', null, null),
      DuplicateOrder(:final orderId?) => (
        'You already have an open order for this service and input.',
        null,
        lead('View order #$orderId', AppDestination.order('$orderId')),
      ),
      DuplicateOrder() => ('You already have an open order for this service and input.', null, toOrders()),
      InsufficientFunds() => (
        'Your balance is too low. Add funds to your wallet, then place the order again.',
        null,
        lead('Add funds', const AppDestination.addFunds()),
      ),
      OrderUnsure() => (_findOut, null, null),
      EarlierOrderPlaced(:final orderId) => (
        'Your last order for this service went through after all, so nothing was ordered now. '
            'Go on only if you want one more.',
        null,
        orderId == null ? toOrders() : lead('View order #$orderId', AppDestination.order('$orderId')),
      ),
      // Each message goes with the next change of its box.
      BoxesRefused() => (form.refusedBoxes.isEmpty ? null : 'Check the highlighted fields.', null, null),
      OrderFailed(:final failure, :final message) => (message, failureReference(failure), null),
    },
  };
  if (form.doubt case final doubt? when !form.isSending) {
    return Refusal(
      'We could not confirm your order, so it may have gone through. ${sentence ?? _findOut}',
      reference: reference ?? failureReference(doubt),
      action: action ?? toOrders(),
    );
  }
  return Refusal(sentence, reference: reference, action: action);
}

const _findOut = 'Pay again to find out: it is never placed twice.';

/// Rows of names and values, at least 48 high, with a line between them.
class OrderRows extends StatelessWidget {
  const OrderRows(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, row) in rows.indexed)
        Container(
          constraints: BoxConstraints(minHeight: index == 0 ? 48 : 49),
          decoration: index == 0
              ? null
              : BoxDecoration(
                  border: Border(top: BorderSide(color: context.colors.line)),
                ),
          child: row,
        ),
    ],
  );
}

/// The shape of the first step while the service is read. What is already known of it stands there at once.
class OrderFormBones extends StatelessWidget {
  const OrderFormBones({required this.known, super.key});

  final Service? known;

  @override
  Widget build(BuildContext context) {
    const row = SizedBox(
      height: 48,
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Bone(width: 92), Bone(width: 52)]),
    );
    return FormFrame(
      padding: orderStepPadding,
      button: const AppButton('Continue to payment', after: LucideIcons.arrowRight, onTap: null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (known case final known?) ...[
            Surface(padding: const EdgeInsets.all(14), child: ServiceHead.of(known)),
            const SizedBox(height: 12),
          ],
          Breathing(
            label: 'Loading the order form',
            child: Column(
              children: [
                if (known == null) ...[
                  const Surface(padding: EdgeInsets.all(14), child: ServiceHeadBones()),
                  const SizedBox(height: 12),
                ],
                const Surface(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 4),
                      Bone(width: 64),
                      SizedBox(height: 11),
                      Bone(height: 52, radius: 14),
                      SizedBox(height: 11),
                      Bone(width: 210),
                      SizedBox(height: 4),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Surface(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 2), child: OrderRows([row, row])),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
