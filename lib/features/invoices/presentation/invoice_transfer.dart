import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_rules.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';

/// The first step of a transfer: where to send the money. An invoice the shop made itself names no method, so the person
/// chooses one of theirs first.
class InvoiceTransfer extends ConsumerWidget {
  const InvoiceTransfer({
    required this.detail,
    required this.method,
    required this.methodField,
    required this.onMethod,
    super.key,
    this.methodError,
    this.attempt = 0,
  });

  final InvoiceDetail detail;

  /// The chosen one, only for an invoice that names none.
  final PaymentMethod? method;

  /// Finds the choice, to bring it back into view when it is missing.
  final Key methodField;

  /// Null while the receipt is being sent.
  final ValueChanged<PaymentMethod>? onMethod;
  final String? methodError;
  final int attempt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chooses = detail.receiptNeedsMethod;
    final instructions = detail.instructionsToShow ?? (chooses ? method?.instructions : null) ?? '';
    return TransferStep(
      number: 1,
      title: 'Send the amount',
      text: switch ((chooses, instructions.isEmpty)) {
        (false, false) => 'Make the transfer with these details.',
        (false, true) => 'Make the transfer, and keep its receipt.',
        (true, _) => 'Choose the method you pay with, then make the transfer.',
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (chooses) KeyedSubtree(key: methodField, child: _choice(context, ref)),
          if (instructions.isNotEmpty) TransferDetails(instructions, key: ValueKey(instructions)),
          if (!chooses && instructions.isEmpty)
            LinkButton('Ask support for the transfer details', onTap: () => _support(context)),
        ],
      ),
    );
  }

  Widget _choice(BuildContext context, WidgetRef ref) {
    final methods = ref.watch(paymentMethodsProvider);
    switch (methods) {
      case AsyncValue(:final value?):
        final usable = receiptMethods(value);
        if (usable.isEmpty) {
          return _Problem(
            'There is no method for a transfer right now.',
            action: 'Contact support',
            onAction: () => _support(context),
          );
        }
        final onMethod = this.onMethod;
        return ChoiceField(
          label: 'Payment method',
          hint: 'Choose a method',
          value: method?.name,
          error: methodError,
          attempt: attempt,
          onTap: onMethod == null ? null : () => unawaited(_choose(context, usable, onMethod)),
        );
      case AsyncError(:final error):
        return _Problem(
          failureText(error is Failure ? error : const InvalidResponseFailure()),
          action: 'Try again',
          onAction: () => ref.invalidate(paymentMethodsProvider),
        );
      default:
        return const Breathing(label: 'Loading the payment methods', child: Bone(height: 78, radius: 14));
    }
  }

  Future<void> _choose(BuildContext context, List<PaymentMethod> usable, ValueChanged<PaymentMethod> onMethod) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet(
      context,
      title: 'Payment method',
      choices: [for (final method in usable) (value: method, label: method.name)],
      chosen: method,
    );
    if (chosen != null && context.mounted) onMethod(chosen);
  }

  static void _support(BuildContext context) => Go.of(context).to(const AppDestination.newTicket());
}

/// Why no method can be chosen, and what helps.
class _Problem extends StatelessWidget {
  const _Problem(this.text, {required this.action, required this.onAction});

  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: AppType.body.copyWith(color: context.colors.inkSoft)),
      LinkButton(action, onTap: onAction),
    ],
  );
}
