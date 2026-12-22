import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/pay_handover.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/pay_guard.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_details.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_parts.dart';
import 'package:imei_hub/features/checkout/presentation/order_form_review.dart';
import 'package:imei_hub/features/checkout/presentation/purchase_parts.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/orders/application/order_form_controller.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// A merchant's order of one service, paid from the wallet: first its details, then the review with the Pay button.
class OrderFormPage extends ConsumerStatefulWidget {
  const OrderFormPage({
    required this.serviceId,
    super.key,
    this.imei,
    this.quantity,
    this.inputs = const {},
    this.known,
  });

  final int serviceId;

  /// What fills the box of the device and the quantity when the form opens.
  final String? imei;
  final int? quantity;

  /// The values of an earlier order, by the keys of its fields. What the service takes no more is left out.
  final Map<String, String> inputs;

  /// The service as the page before showed it: its name and picture stand here while the form is read.
  final Service? known;

  @override
  ConsumerState<OrderFormPage> createState() => _OrderFormPageState();
}

class _OrderFormPageState extends ConsumerState<OrderFormPage> {
  final _boxes = FormBoxes(const []);
  final _payButton = GlobalKey<HandoverSourceState>();
  late final UploadSlot _slot = (name: 'order-${widget.serviceId}', use: FileUse.orderInput);

  /// False until a form that an older page of the same service left open starts over for this page.
  late bool _ready;

  /// From the question for the fingerprint until the answer of the shop is on screen: a tap before that was not meant for it.
  bool _paying = false;

  OrderFormController get _form => ref.read(orderFormProvider(widget.serviceId).notifier);

  @override
  void initState() {
    super.initState();
    final form = ref.listenManual(orderFormProvider(widget.serviceId), _changed).read();
    _ready = form is! OrderFormOpen;
    if (form is OrderFormOpen) WidgetsBinding.instance.addPostFrameCallback((_) => _startOver(form.draft));
  }

  @override
  void dispose() {
    _boxes.dispose();
    super.dispose();
  }

  void _changed(OrderFormState? before, OrderFormState now) {
    if (now is! OrderFormOpen) return;
    if (before is! OrderFormOpen) return _prefill(now.draft);
    // The shop refused a box: the review leads back to it.
    if (before.step == OrderStep.review && now.step == OrderStep.details) _showFirst(now.draft.firstBox(now.messages));
  }

  void _startOver(OrderDraft draft) {
    if (!mounted) return;
    _form.editDetails();
    _prefill(draft);
    setState(() => _ready = true);
  }

  void _prefill(OrderDraft draft) {
    for (final field in draft.detail.fields) {
      if (widget.inputs[field.key] case final value? when field.check(value) == null) _form.setField(field.key, value);
    }
    final boxes = draft.detail.fields.where((field) => field.type == OrderFieldType.imei);
    final box = boxes.where((field) => field.isMainInput).firstOrNull ?? boxes.firstOrNull;
    if (widget.imei case final imei? when box != null && !widget.inputs.containsKey(box.key)) {
      _form.setField(box.key, imei);
    }
    if (widget.quantity case final quantity? when draft.rule.parse('$quantity') != null) _form.setQuantity('$quantity');
  }

  void _showFirst(String? box) {
    if (box != null) setState(() => _boxes.leadTo(box));
  }

  void _continue() {
    // Going on now would order without the file.
    if (ref.read(fileUploadProvider(_slot)) is UploadRunning) {
      NoticeHost.of(context).problem('Your file is still being uploaded.');
      Haptics.refusal();
      return _boxes.leadTo(fileBox);
    }
    _showFirst(_form.proceed());
  }

  Future<void> _pay(String total) async {
    if (_paying) return;
    _paying = true;
    // The question can stand for long: only what is on screen now is confirmed.
    final shown = switch (ref.read(orderFormProvider(widget.serviceId))) {
      OrderFormOpen(:final draft) => draft,
      _ => null,
    };
    try {
      if (await confirmPayment(context, ref, amount: total) && mounted) await _form.place(shown: shown);
    } finally {
      unawaited(WidgetsBinding.instance.endOfFrame.then((_) => _paying = false));
    }
    if (mounted) _handOver();
  }

  /// Only the page whose button was pressed goes on: an older page of the same service sees the same form.
  void _handOver() {
    if (ref.read(orderFormProvider(widget.serviceId)) case OrderFormOpen(:final draft, placedOrderId: final id?)) {
      final service = draft.detail.service;
      Go.of(context).placed(
        PlacedOrder.merchant(id, service: service.name, type: service.type, art: _artOf(service)),
        from: _payButton.currentState?.leave(),
      );
    }
  }

  ServiceArt _artOf(MerchantService service) =>
      widget.known?.art ?? ServiceArt(type: service.type, title: service.name);

  @override
  Widget build(BuildContext context) {
    final form = _ready ? ref.watch(orderFormProvider(widget.serviceId)) : const OrderFormLoading();
    final (review, placed) = switch (form) {
      OrderFormOpen(:final step, :final placedOrderId) => (step == OrderStep.review, placedOrderId != null),
      _ => (false, false),
    };
    return PopScope(
      canPop: !review || placed,
      onPopInvokedWithResult: (left, _) {
        if (!left) _form.editDetails();
      },
      child: AppPage(
        bar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TopBar(review ? 'Review and pay' : 'Service details'),
            if (form is OrderFormLoading || form is OrderFormOpen) StepBar(review: review),
          ],
        ),
        child: LoadingSwap(
          ready: form is! OrderFormLoading,
          waiting: OrderFormBones(known: widget.known),
          child: switch (form) {
            OrderFormLoading() => const SizedBox.expand(),
            final OrderFormOpen form => _steps(form, review: review),
            OrderFormFailed(:final failure) => _Message(FailureMessage(failure, onRetry: _form.reload)),
            OrderFormUnavailable() => _Message(
              ref.watch(accountScopeOrNullProvider) == null ? const _SignedOut() : const _Unavailable(),
            ),
          },
        ),
      ),
    );
  }

  Widget _steps(OrderFormOpen form, {required bool review}) {
    final service = form.draft.detail.service;
    final head = ServiceHead(name: service.name, note: service.category.name, art: _artOf(service));
    final total = moneyText(ref, form.draft.total);
    return _SlidingSteps(
      review: review,
      details: OrderDetailsStep(form, head: head, boxes: _boxes, slot: _slot, controller: _form, onContinue: _continue),
      payment: OrderReviewStep(
        form,
        head: head,
        slot: _slot,
        total: total,
        payButton: _payButton,
        onPay: form.reloadFailure == null ? () => _pay(total) : _form.reload,
      ),
    );
  }
}

/// The two steps beside each other, which slide like pages. Both stay, so whoever comes back finds the same place.
class _SlidingSteps extends StatelessWidget {
  const _SlidingSteps({required this.review, required this.details, required this.payment});

  final bool review;
  final Widget details;
  final Widget payment;

  static Widget _at(double place, Widget step, {required bool shown}) => Offstage(
    offstage: place.abs() >= 1,
    child: FractionalTranslation(
      translation: Offset(place, 0),
      child: IgnorePointer(
        ignoring: !shown,
        child: ExcludeFocus(
          excluding: !shown,
          child: ExcludeSemantics(excluding: !shown, child: step),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Between(
    on: review,
    duration: Motion.enter,
    builder: (context, place, _) => ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          _at(-place, details, shown: !review),
          _at(
            1 - place,
            PayGuardPlace(reached: review && place == 1, child: payment),
            shown: review,
          ),
        ],
      ),
    ),
  );
}

/// Why there is no form.
class _Message extends StatelessWidget {
  const _Message(this.message);

  final Widget message;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: SingleChildScrollView(padding: const EdgeInsets.all(AppPage.side), child: message),
  );
}

class _Unavailable extends StatelessWidget {
  const _Unavailable();

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.ban,
    title: 'Not available for your account',
    text: 'Your account cannot order this service. Browse the shop for the services you can order.',
    actions: [
      AppButton(
        'Browse services',
        kind: ButtonKind.stage,
        onTap: () => Go.of(context).to(const AppDestination.services(), replace: true),
      ),
    ],
  );
}

/// The session ended while the form was open.
class _SignedOut extends StatelessWidget {
  const _SignedOut();

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.lock,
    title: 'You are signed out',
    text: 'Sign in again to order this service.',
    actions: [
      AppButton('Sign in', kind: ButtonKind.stage, onTap: () => Go.of(context).to(const AppDestination.signIn())),
    ],
  );
}
