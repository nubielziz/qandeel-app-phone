import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/orders/application/merchant_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';

/// What a merchant can ask for an order, each with the words of its question.
enum OrderAction {
  cancel(
    title: 'Cancel this order?',
    text: 'The amount held for this order returns to your wallet. This cannot be undone.',
    confirm: 'Yes, cancel the order',
    keep: 'Keep the order',
    kind: ButtonKind.danger,
    done: 'Order cancelled. The amount was returned to your wallet.',
  ),
  verify(
    title: 'Request verification',
    text: 'If you doubt the result, ask our team to verify it. You can do this once.',
    confirm: 'Request verification',
    keep: 'Not now',
    kind: ButtonKind.primary,
    done: 'Verification requested',
  );

  const OrderAction({
    required this.title,
    required this.text,
    required this.confirm,
    required this.keep,
    required this.kind,
    required this.done,
  });

  final String title;
  final String text;
  final String confirm;
  final String keep;
  final ButtonKind kind;
  final String done;

  /// Whether [order] still allows it.
  bool isOpenIn(MerchantOrder order) => this == cancel ? order.canCancel : order.canVerify;

  /// Whether [order] shows that it was carried out, whatever its answer said.
  bool isDoneIn(MerchantOrder order) => switch (this) {
    cancel => order.status == OrderStatus.rejected,
    verify => order.verificationStatus == VerificationStatus.requested,
  };
}

/// Asks before [action] is done. The order below does not change by itself while the question is open.
Future<void> askOrderAction(BuildContext context, WidgetRef ref, int orderId, OrderAction action) async {
  final detail = merchantOrderProvider(orderId);
  final last = orderActionProvider(orderId);
  // Carried out a moment ago, and the button is still there: only the order as it is now can say what is left to ask.
  if (ref.read(last) is ActionDone) {
    await ref.read(detail.notifier).refresh();
    // Another tap has waited for the same.
    if (!context.mounted || ref.read(last) is! ActionDone) return;
  }
  ref.read(last.notifier).reset();
  // The button of an order that ended just now stays until its ring has closed.
  final order = ref.read(detail).value?.order;
  if (order != null && !action.isOpenIn(order)) return;
  final release = ref.read(detail.notifier).hold();
  try {
    await showSheet<void>(context, label: action.title, builder: (_) => _OrderActionSheet(orderId, action));
  } finally {
    release();
  }
}

class _OrderActionSheet extends ConsumerWidget {
  const _OrderActionSheet(this.orderId, this.action);

  final int orderId;
  final OrderAction action;

  Future<void> _send(BuildContext context, WidgetRef ref) async {
    final provider = orderActionProvider(orderId);
    final container = ProviderScope.containerOf(context, listen: false);
    final notices = NoticeHost.of(context);
    final navigator = Navigator.of(context);
    final sheet = ModalRoute.of(context);
    final controller = ref.read(provider.notifier);
    await (action == OrderAction.cancel ? controller.cancel() : controller.verify());
    // The sheet can have been closed before the answer came.
    final isOpen = sheet?.isCurrent ?? false;
    switch (container.read(provider)) {
      case ActionDone():
        if (isOpen) navigator.pop();
        notices.done(action.done);
      case ActionFailed(:final failure) when !isOpen:
        notices.problem(failureText(failure));
        Haptics.refusal();
      case ActionIdle() || ActionRunning() || ActionFailed():
    }
  }

  /// The order moved on while the question was open: there is nothing left to answer.
  void _close(BuildContext context, WidgetRef ref, MerchantOrder order) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    final notices = NoticeHost.of(context);
    final failure = ref.read(orderActionProvider(orderId)).failure;
    Navigator.pop(context);
    // Without an answer only the order itself can say that it was carried out.
    if (failure != null && failure.isOutcomeUnknown && action.isDoneIn(order)) {
      notices.done(action.done);
    } else if (failure != null) {
      notices.problem(failureText(failure));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(orderActionProvider(orderId));
    ref.listen(merchantOrderProvider(orderId), (_, detail) {
      final order = detail.value?.order;
      if (order == null || ref.read(orderActionProvider(orderId)).isRunning || action.isOpenIn(order)) return;
      _close(context, ref, order);
    });
    return SheetMessage(
      title: action.title,
      text: action.text,
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Refusal.of(state.failure, padding: const EdgeInsets.only(bottom: 10)),
            AppButton(action.confirm, kind: action.kind, busy: state.isRunning, onTap: () => _send(context, ref)),
          ],
        ),
        AppButton(action.keep, kind: ButtonKind.outline, onTap: () => Navigator.pop(context)),
      ],
    );
  }
}
