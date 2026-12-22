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
}

/// Asks before [action] is done. The order below does not change by itself while the question is open.
Future<void> askOrderAction(BuildContext context, WidgetRef ref, int orderId, OrderAction action) async {
  final release = ref.read(merchantOrderProvider(orderId).notifier).hold();
  ref.read(orderActionProvider(orderId).notifier).reset();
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(orderActionProvider(orderId));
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
