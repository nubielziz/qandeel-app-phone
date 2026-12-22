import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_file.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_parts.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';

/// The first step: every box the service asks for, its price and its delivery time.
class OrderDetailsStep extends ConsumerWidget {
  const OrderDetailsStep(
    this.form, {
    required this.head,
    required this.boxes,
    required this.slot,
    required this.controller,
    required this.onContinue,
    super.key,
  });

  final OrderFormOpen form;
  final Widget head;
  final FormBoxes boxes;
  final UploadSlot slot;
  final OrderFormController controller;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = form.draft;
    final messages = form.messages;
    final MerchantServiceDetail(:service, :fields, :references) = draft.detail;
    final choosesQuantity = draft.rule.mode is RangeQuantity || draft.rule.mode is PackQuantity;
    // In the order in which `firstBox` looks for a message.
    final entries = [
      if (choosesQuantity)
        boxes.box(
          quantityBox,
          _QuantityBox(
            rule: draft.rule,
            typed: draft.quantityText,
            focus: boxes.focusOf(quantityBox),
            error: messages[quantityBox],
            attempt: boxes.attempt,
            onChanged: controller.setQuantity,
          ),
        ),
      for (final field in fields)
        boxes.box(
          inputBox(field.key),
          OrderFieldBox(
            field: field,
            value: draft.values[field.key] ?? '',
            focus: boxes.focusOf(inputBox(field.key)),
            error: messages[inputBox(field.key)],
            attempt: boxes.attempt,
            onChanged: (typed) => controller.setField(field.key, typed),
          ),
        ),
      if (draft.takesFile)
        boxes.box(
          fileBox,
          OrderFileBox(
            slot: slot,
            // A service that also asks for texts can be ordered with them alone.
            required: fields.isEmpty,
            error: messages[fileBox],
            attempt: boxes.attempt,
            onStored: controller.setFile,
          ),
        ),
    ];
    return FormFrame(
      padding: orderStepPadding,
      refusal: orderRefusal(context, ref, form),
      button: AppButton('Continue to payment', onTap: onContinue),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Surface(padding: const EdgeInsets.all(14), child: head),
          const SizedBox(height: 12),
          if (entries.isNotEmpty) ...[
            Surface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, entry) in entries.indexed) ...[
                    if (index > 0)
                      Container(
                        height: 1,
                        margin: const EdgeInsets.only(top: 16, bottom: 14),
                        color: context.colors.line,
                      ),
                    entry,
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Surface(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: OrderRows([
              if (service.delivery.time.isNotEmpty) ValueRow('Delivery time', service.delivery.time),
              if (draft.rule.mode is ExactQuantity) ValueRow('Quantity', draft.rule.ruleText),
              if (draft.quantity == 1)
                ValueRow('Your price', moneyText(ref, service.price))
              else ...[
                ValueRow('Your price per unit', moneyText(ref, service.price)),
                ValueRow('Total', moneyText(ref, draft.total)),
              ],
            ]),
          ),
          if (service.info.isNotEmpty || references.isNotEmpty) ...[
            const SizedBox(height: 12),
            RowGroup(
              children: [
                if (service.info.isNotEmpty)
                  LinkRow(
                    icon: LucideIcons.info,
                    title: 'About this service',
                    onTap: () => unawaited(_showAbout(context, service.info)),
                  ),
                if (references.isNotEmpty)
                  LinkRow(
                    icon: LucideIcons.fileText,
                    title: 'Reference lists',
                    onTap: () => unawaited(_showReferences(context, references)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// How many units: a number to type, or one of the packs.
class _QuantityBox extends StatefulWidget {
  const _QuantityBox({
    required this.rule,
    required this.typed,
    required this.focus,
    required this.error,
    required this.attempt,
    required this.onChanged,
  });

  final QuantityRule rule;
  final String typed;
  final FocusNode focus;
  final String? error;
  final int attempt;
  final ValueChanged<String> onChanged;

  @override
  State<_QuantityBox> createState() => _QuantityBoxState();
}

class _QuantityBoxState extends State<_QuantityBox> {
  late final TextEditingController _text = TextEditingController(text: widget.typed);

  @override
  void didUpdateWidget(_QuantityBox old) {
    super.didUpdateWidget(old);
    if (widget.typed != _text.text) _text.text = widget.typed;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _choose(List<int> packs) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showChoiceSheet(
      context,
      title: 'Quantity',
      choices: [for (final pack in packs) (value: pack, label: formatNumber(pack))],
      chosen: widget.rule.parse(widget.typed),
    );
    if (chosen != null && mounted) widget.onChanged('$chosen');
  }

  @override
  Widget build(BuildContext context) {
    final _QuantityBox(:rule, :typed, :error, :attempt) = widget;
    if (rule.mode case PackQuantity(:final options)) {
      return ChoiceField(
        label: 'Quantity',
        value: switch (rule.parse(typed)) {
          final quantity? => formatNumber(quantity),
          null => null,
        },
        error: error,
        attempt: attempt,
        onTap: () => unawaited(_choose(options)),
      );
    }
    return AppField(
      label: 'Quantity',
      controller: _text,
      focus: widget.focus,
      error: error,
      attempt: attempt,
      note: rule.ruleText,
      keyboard: TextInputType.number,
      action: TextInputAction.next,
      // The largest quantity the shop takes has six digits.
      formatters: [LengthLimitingTextInputFormatter(6)],
      tabular: true,
      onChanged: widget.onChanged,
    );
  }
}

Future<void> _showAbout(BuildContext context, String info) => showSheet<void>(
  context,
  label: 'About this service',
  builder: (context) => SheetMessage(
    title: 'About this service',
    text: info,
    actions: [AppButton('Close', kind: ButtonKind.outline, onTap: () => Navigator.pop(context))],
  ),
);

Future<void> _showReferences(BuildContext context, List<ServiceReference> references) => showSheet<void>(
  context,
  label: 'Reference lists',
  list: true,
  builder: (context) => ListSheet(title: 'Reference lists', child: _References(references)),
);

/// The values the supplier knows, list by list: to look up what a box asks for.
class _References extends StatelessWidget {
  const _References(this.references);

  final List<ServiceReference> references;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = [
      for (final (list, title) in const [
        (ServiceReferenceList.model, 'Models'),
        (ServiceReferenceList.network, 'Networks'),
        (ServiceReferenceList.mep, 'MEP codes'),
      ])
        if (references.where((entry) => entry.list == list).toList() case final entries when entries.isNotEmpty) ...[
          SectionTitle(title),
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Text(entry.label, style: AppType.body),
            ),
        ],
    ];
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 0, 16, ListSheet.endOf(context)),
      itemCount: lines.length + 1,
      itemBuilder: (context, index) => index == 0
          ? Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'These lists are for your information. They cannot be chosen when you place an order.',
                style: AppType.small.copyWith(color: colors.inkSoft),
              ),
            )
          : lines[index - 1],
    );
  }
}
