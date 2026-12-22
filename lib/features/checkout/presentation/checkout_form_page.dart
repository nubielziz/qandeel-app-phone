import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_controller.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_page.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_parts.dart';
import 'package:imei_hub/features/checkout/presentation/purchase_parts.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// The first step of a customer's purchase: what the service asks for, and the price it will have.
class CheckoutFormPage extends ConsumerStatefulWidget {
  const CheckoutFormPage({required this.slug, super.key, this.quantity, this.imei, this.known});

  final String slug;
  final int? quantity;

  /// Fills the box of the IMEI once.
  final String? imei;

  /// The service as the page before showed it, so that its name and picture are there at once.
  final Service? known;

  @override
  ConsumerState<CheckoutFormPage> createState() => _CheckoutFormPageState();
}

class _CheckoutFormPageState extends ConsumerState<CheckoutFormPage> with LeavesOnce {
  late final CheckoutStart _start = (slug: widget.slug, quantity: widget.quantity);
  final _boxes = FormBoxes(const []);
  bool _prefilled = false;

  /// The form stays on screen while the checkout it opened slides over it.
  FormReady? _filled;

  @override
  void initState() {
    super.initState();
    ref.listenManual(checkoutFormProvider(_start), (_, next) => _follow(next), fireImmediately: true);
  }

  @override
  void dispose() {
    _boxes.dispose();
    super.dispose();
  }

  CheckoutFormController get _form => ref.read(checkoutFormProvider(_start).notifier);

  void _follow(CheckoutFormState next) {
    switch (next) {
      case FormReady():
        _filled = next;
        if (!_prefilled) scheduleMicrotask(_prefill);
      case FormMerchant(:final serviceId):
        leave(() => _toOrderForm(serviceId));
      case FormOpened(:final token):
        leave(() => unawaited(_toCheckout(token)));
      case FormLoading() || FormUnavailable() || FormSignIn() || FormClosed():
        _filled = null;
    }
  }

  void _prefill() {
    final form = mounted ? ref.read(checkoutFormProvider(_start)) : null;
    if (_prefilled || form is! FormReady) return;
    _prefilled = true;
    final imei = widget.imei;
    if (imei == null) return;
    final boxes = form.service.fields.where((field) => field.type == OrderFieldType.imei);
    final box = boxes.where((field) => field.isMainInput).firstOrNull ?? boxes.firstOrNull;
    if (box != null && (form.inputs[box.key] ?? '').isEmpty) _form.setInput(box.key, imei);
  }

  void _toOrderForm(int serviceId) =>
      Go.of(context).orderAgain(serviceId, imei: widget.imei, quantity: widget.quantity, replace: true);

  /// The form stays under the checkout, so whoever comes back to correct something finds what was typed.
  Future<void> _toCheckout(String token) async {
    final art = (_filled?.service.service ?? widget.known)?.art;
    final startsAgain = await Navigator.of(context)
        .push(MaterialPageRoute<bool>(builder: (_) => CheckoutPage(token, art: art, overForm: true)));
    if (!mounted || !context.isOpenPage) return;
    final kept = ref.read(unfinishedCheckoutProvider);
    // The money of a payment page can still arrive: a step back must not lead to a second payment.
    if (startsAgain != true && kept != null && kept.token == token && kept.paymentStarted) return context.leavePage();
    stay();
    _form.takeUpAgain();
    _follow(ref.read(checkoutFormProvider(_start)));
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _form.submit();
    if (!mounted) return;
    if (ref.read(checkoutFormProvider(_start)) case FormReady(:final errors, :final service) when errors.isNotEmpty) {
      final drawn = [
        'quantity',
        for (final field in service.fields) 'inputs.${field.key}',
        'email',
        'country',
        'region',
      ];
      if (drawn.where(errors.containsKey).firstOrNull case final first?) {
        setState(() => _boxes.leadTo(first));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(checkoutFormProvider(_start));
    final message = _message(state);
    final form = state is FormReady ? state : _filled;
    return AppPage(
      bar: const TopBar('Service details'),
      child: message != null
          ? MiddleOfPage(child: message)
          : Column(
              children: [
                const StepBar(),
                Expanded(
                  child: LoadingSwap(
                    ready: form != null,
                    waiting: _FormBones(known: widget.known),
                    child: form == null
                        ? const SizedBox.shrink()
                        : FormFrame(
                            padding: _contentPadding,
                            refusal: checkoutRefusal(context, form.problem),
                            button: AppButton(
                              'Continue to payment',
                              after: LucideIcons.arrowRight,
                              busy: form.sending || state is FormOpened,
                              onTap: () => unawaited(_submit()),
                            ),
                            child: _FormContent(form: form, boxes: _boxes, actions: _form),
                          ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Why there is no form, or null.
  Widget? _message(CheckoutFormState state) => switch (state) {
    FormLoading() || FormReady() || FormOpened() => null,
    FormUnavailable(:final failure) when isRefusedAddress(widget.slug, failure) => _byOurTeam(
      LucideIcons.fileText,
      'It cannot be ordered in the app. Our team will help you with it.',
    ),
    FormUnavailable(:final failure) => FailureMessage(failure, onRetry: _form.retry),
    FormSignIn() => StageMessage(
      icon: LucideIcons.lockKeyhole,
      title: 'Sign in to buy',
      text: 'Checkout is open to signed-in accounts only. Sign in or create an account to continue.',
      actions: [
        AppButton('Sign in', kind: ButtonKind.stage, onTap: () => Go.of(context).to(const AppDestination.signIn())),
        AppButton(
          'Create an account',
          kind: ButtonKind.stageQuiet,
          onTap: () => Go.of(context).to(const AppDestination.signUp()),
        ),
      ],
    ),
    FormMerchant(:final serviceId) => MerchantMessage(onOrder: () => _toOrderForm(serviceId)),
    FormClosed(reason: CheckoutClosedReason.gone) => StageMessage(
      icon: LucideIcons.searchX,
      title: 'Service not found',
      text: 'This service does not exist or is not for sale any more.',
      actions: [
        AppButton(
          'Browse services',
          kind: ButtonKind.stage,
          onTap: () => Go.of(context).to(const AppDestination.services(), replace: true),
        ),
      ],
    ),
    FormClosed(reason: CheckoutClosedReason.file) => _byOurTeam(
      LucideIcons.fileArchive,
      'File services are handled by our team. Contact support to order it.',
    ),
  };

  Widget _byOurTeam(LucideIcon icon, String text) => StageMessage(
    icon: icon,
    title: 'This service cannot be bought online yet',
    text: text,
    actions: [
      AppButton(
        'Contact support',
        kind: ButtonKind.stage,
        onTap: () => Go.of(context).to(const AppDestination.support()),
      ),
    ],
  );
}

const _contentPadding = EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, 20);

class _ServiceCard extends StatelessWidget {
  const _ServiceCard(this.service);

  final Service service;

  @override
  Widget build(BuildContext context) => Surface(padding: const EdgeInsets.all(14), child: ServiceHead.of(service));
}

class _FormContent extends ConsumerWidget {
  const _FormContent({required this.form, required this.boxes, required this.actions});

  final FormReady form;
  final FormBoxes boxes;
  final CheckoutFormController actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = form.service;
    final asked = [
      if (form.asksQuantity)
        boxes.box(
          'quantity',
          QuantityBox(
            rule: service.quantity,
            value: form.quantity,
            error: form.errors['quantity'],
            attempt: boxes.attempt,
            onChanged: actions.setQuantity,
          ),
        ),
      for (final field in service.fields)
        boxes.box(
          'inputs.${field.key}',
          OrderFieldBox(
            field: field,
            value: form.inputs[field.key] ?? '',
            focus: boxes.focusOf('inputs.${field.key}'),
            error: form.errors['inputs.${field.key}'],
            attempt: boxes.attempt,
            onChanged: (value) => actions.setInput(field.key, value),
          ),
        ),
    ];
    final person = [
      if (!form.emailLocked)
        boxes.box(
          'email',
          _EmailBox(
            value: form.email,
            error: form.errors['email'],
            attempt: boxes.attempt,
            last: !form.asksCountry,
            onChanged: actions.setEmail,
          ),
        ),
      if (form.asksCountry)
        boxes.box(
          'country',
          CountryField(
            country: form.country,
            offered: ref.watch(offeredCountriesProvider).value,
            error: form.errors['country'],
            attempt: boxes.attempt,
            note: 'Your country decides which tax applies to this order.',
            onChanged: actions.setCountry,
          ),
        ),
      if (form.regions.isNotEmpty) boxes.box('region', _region(context)),
    ];
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ServiceCard(service.service),
          Opening(
            child: form.quantityChanged
                ? const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: InfoStrip('The quantities this service sells have changed. We chose an allowed one.'),
                  )
                : null,
          ),
          for (final card in [asked, person])
            if (card.isNotEmpty) ...[const SizedBox(height: 12), _BoxCard(card)],
          const SizedBox(height: 12),
          _PriceCard(form),
          const SizedBox(height: 12),
          const SecurityCheckCard(),
        ],
      ),
    );
  }

  Widget _region(BuildContext context) => ChoiceField(
    label: 'Region',
    hint: 'Choose your region',
    value: form.region.isEmpty ? null : form.region,
    error: form.errors['region'],
    attempt: boxes.attempt,
    note: 'Leave it open when your region is not in the list.',
    onTap: () async {
      FocusManager.instance.primaryFocus?.unfocus();
      final next = await showChoiceSheet(
        context,
        title: 'Region',
        choices: [
          (value: '', label: 'My region is not listed'),
          for (final region in form.regions) (value: region, label: region),
        ],
        chosen: form.region,
      );
      if (next != null) actions.setRegion(next);
    },
  );
}

/// Boxes of a form on one card. A line sets the first one apart, which is what the service is about.
class _BoxCard extends StatelessWidget {
  const _BoxCard(this.boxes);

  final List<Widget> boxes;

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, box) in boxes.indexed) ...[
          if (index == 1)
            Container(height: 1, margin: const EdgeInsets.fromLTRB(0, 16, 0, 14), color: context.colors.line)
          else if (index > 1)
            const SizedBox(height: 14),
          box,
        ],
      ],
    ),
  );
}

class _EmailBox extends StatefulWidget {
  const _EmailBox({
    required this.value,
    required this.error,
    required this.attempt,
    required this.last,
    required this.onChanged,
  });

  final String value;
  final String? error;
  final int attempt;
  final bool last;
  final ValueChanged<String> onChanged;

  @override
  State<_EmailBox> createState() => _EmailBoxState();
}

class _EmailBoxState extends State<_EmailBox> {
  late final _text = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(_EmailBox old) {
    super.didUpdateWidget(old);
    mirrorText(_text, widget.value);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppField(
    label: 'Email',
    controller: _text,
    note: 'Your receipt and order updates are sent here.',
    error: widget.error,
    attempt: widget.attempt,
    keyboard: TextInputType.emailAddress,
    action: widget.last ? TextInputAction.done : TextInputAction.next,
    autofill: const [AutofillHints.email],
    onChanged: widget.onChanged,
  );
}

/// The time and the price of the order. The amounts are estimates until the checkout is open.
class _PriceCard extends ConsumerWidget {
  const _PriceCard(this.form);

  final FormReady form;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = form.service.service;
    final count = form.orderedQuantity;
    final taxed = form.isTaxKnown && !form.estimatedTax.isZero;
    final note = form.pricing
        ? 'Updating the price…'
        : form.isTaxKnown
        ? 'The final price, including tax, is locked for 30 minutes on the next step.'
        : 'Tax is added once you choose your country.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedOpacity(
          opacity: form.pricing ? 0.55 : 1,
          duration: context.motion(Motion.exit),
          child: ValueCard(
            rows: [
              if (service.delivery.time.isNotEmpty) ValueRow('Delivery time', service.delivery.time),
              if (count > 1) ...[
                if (!form.asksQuantity) ValueRow('Quantity', formatNumber(count)),
                ValueRow('Price per unit', moneyText(ref, service.price.net)),
              ],
              if (taxed) ...[
                ValueRow(count > 1 ? 'Subtotal' : 'Price', moneyText(ref, form.estimatedNet)),
                ValueRow('Tax (${formatPercent(service.price.taxRate)})', moneyText(ref, form.estimatedTax)),
              ],
              ValueRow(count > 1 || taxed ? 'Estimated total' : 'Price', moneyText(ref, form.estimatedTotal)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 9, 4, 0),
          child: Text(note, style: AppType.caption.copyWith(color: context.colors.inkFaint)),
        ),
      ],
    );
  }
}

/// The shape of the form. The service stands there at once when the page before knew it.
class _FormBones extends StatelessWidget {
  const _FormBones({required this.known});

  final Service? known;

  @override
  Widget build(BuildContext context) => FormFrame(
    padding: _contentPadding,
    button: const AppButton('Continue to payment', after: LucideIcons.arrowRight, onTap: null),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (known case final known?) _ServiceCard(known),
        Breathing(
          label: 'Loading the order form',
          child: Column(
            spacing: 12,
            children: [
              if (known == null) const Surface(padding: EdgeInsets.all(14), child: ServiceHeadBones()),
              const Surface(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Bone(width: 96, height: 12),
                    SizedBox(height: 14),
                    Bone(height: 52, radius: 14),
                    SizedBox(height: 14),
                    Bone(width: 214, height: 10),
                  ],
                ),
              ),
              const ValueRowBones(count: 2),
            ],
          ),
        ),
      ],
    ),
  );
}
