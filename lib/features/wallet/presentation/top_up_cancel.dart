import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/domain/top_up_refusal.dart';

/// Cancels a transfer that will not be made, after a question.
class TopUpCancel extends StatelessWidget {
  const TopUpCancel(this.id, {super.key, this.enabled = true});

  final int id;

  /// False while a receipt is being sent.
  final bool enabled;

  @override
  Widget build(BuildContext context) => AppButton(
    'Cancel top-up',
    kind: ButtonKind.text,
    color: context.colors.danger,
    onTap: enabled
        ? () {
            FocusManager.instance.primaryFocus?.unfocus();
            unawaited(showSheet<void>(context, label: 'Cancel this top-up', builder: (_) => _CancelSheet(id)));
          }
        : null,
  );
}

class _CancelSheet extends ConsumerWidget {
  const _CancelSheet(this.id);

  final int id;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final notices = NoticeHost.of(context);
    final cancel = topUpCancelProvider(id);
    final cancelled = await ref.read(cancel.notifier).cancel();
    if (!context.mounted) return;
    final failure = ref.read(cancel).failure;
    // A top-up that moved on in the meantime has nothing left to cancel: its page shows what it is now.
    if (cancelled == null && (failure == null || !hasMovedOn(failure))) return;
    Navigator.pop(context);
    if (cancelled != null) {
      notices.done('Top-up cancelled');
      Haptics.success();
    } else {
      notices.problem(topUpRefusals(failure!, TopUpAction.cancel).first.text);
      Haptics.refusal();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(topUpCancelProvider(id));
    final failure = state.failure;
    return SheetMessage(
      title: 'Cancel this top-up?',
      text:
          'Nothing is charged. If you have already sent the transfer, keep the top-up and upload your receipt instead.',
      actions: [
        Refusal(
          failure == null ? null : topUpRefusals(failure, TopUpAction.cancel).first.text,
          reference: failure == null ? null : failureReference(failure),
        ),
        AppButton('Yes, cancel it', kind: ButtonKind.danger, busy: state.isRunning, onTap: () => _cancel(context, ref)),
        AppButton('Keep it', kind: ButtonKind.outline, onTap: state.isRunning ? null : () => Navigator.pop(context)),
      ],
    );
  }
}
