import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/order_words.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/pay_handover.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/checkout/application/checkout_form_state.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/application/countdown_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_controller.dart';
import 'package:imei_hub/features/checkout/application/open_checkout_state.dart';
import 'package:imei_hub/features/checkout/domain/balance_option.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/countdown.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_parts.dart';
import 'package:imei_hub/features/checkout/presentation/checkout_status.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart' show PaymentIconKind;
import 'package:material_ui/material_ui.dart';

/// Where the Pay button stands, for the page of the placed order that takes over from it.
final class PayButtonPlace {
  HandoverSourceState? Function()? _button;

  /// Call it right before that page opens. Null when no button is on the screen.
  Rect? take() => _button?.call()?.leave();
}

/// What is bought, how it is paid and what is agreed to.
class CheckoutReview extends ConsumerStatefulWidget {
  const CheckoutReview({
    required this.token,
    required this.state,
    required this.art,
    required this.payButton,
    required this.onRestart,
    required this.onSeeStatus,
    super.key,
  });

  final String token;

  /// Null while the checkout is being read.
  final CheckoutOpen? state;
  final ServiceArt? art;
  final PayButtonPlace payButton;
  final ValueChanged<CheckoutStart?> onRestart;

  /// Leads to the payment that was already started, or null when there is none.
  final VoidCallback? onSeeStatus;

  @override
  ConsumerState<CheckoutReview> createState() => _CheckoutReviewState();
}

class _CheckoutReviewState extends ConsumerState<CheckoutReview> {
  final _handover = GlobalKey<HandoverSourceState>();
  final _boxes = FormBoxes();
  int _attempt = 0;
  bool _confirming = false;

  /// The button of the empty page has paid nothing, so nothing grows out of it.
  HandoverSourceState? _button() => widget.state == null ? null : _handover.currentState;

  @override
  void initState() {
    super.initState();
    widget.payButton._button = _button;
  }

  @override
  void dispose() {
    if (widget.payButton._button == _button) widget.payButton._button = null;
    _boxes.dispose();
    super.dispose();
  }

  OpenCheckoutController get _checkout => ref.read(openCheckoutProvider(widget.token).notifier);

  CheckoutOpen? get _open => switch (ref.read(openCheckoutProvider(widget.token))) {
    final CheckoutOpen open => open,
    _ => null,
  };

  /// [due] is what leaves the store balance.
  Future<void> _pay(String due) async {
    final open = _open;
    if (open == null || _confirming) return;
    setState(() => _attempt++);
    final agreed = open.checkout.consent.missing.every(open.accepted.contains);
    if (agreed && open.choice is BalanceChoice && !await _confirm(due)) return;
    await _checkout.pay();
    if (!mounted) return;
    final missing = _open?.unticked ?? const <ConsentPurpose>{};
    if (missing.isNotEmpty) _boxes.reveal(open.checkout.consent.requiredPurposes.firstWhere(missing.contains).name);
  }

  Future<bool> _confirm(String due) async {
    _confirming = true;
    try {
      // The balance can be gone by the time it is confirmed, and nothing else was.
      return await confirmPayment(context, ref, amount: due) && mounted && _open?.choice is BalanceChoice;
    } finally {
      _confirming = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.state;
    final balance = open?.choice is BalanceChoice;
    final due = open == null ? '' : moneyText(ref, open.checkout.usd.gross);
    final total = open == null || balance ? due : moneyText(ref, open.checkout.display.gross);
    final unticked = open?.unticked.isNotEmpty ?? false;
    final colors = context.colors;
    return AppPage(
      bar: const TopBar('Review and pay'),
      bottom: CheckoutBar(
        problem: open?.problem,
        onReopen: () => widget.onRestart(open?.restart),
        button: HandoverSource(
          key: _handover,
          child: AppButton(
            open == null ? 'Pay' : 'Pay $total',
            icon: LucideIcons.lock,
            height: 56,
            busy: open?.payment is PaymentSending,
            onTap: open?.choice == null ? null : () => unawaited(_pay(due)),
          ),
        ),
        note: Semantics(
          liveRegion: unticked,
          child: Text(
            unticked
                ? 'Tick the boxes in red to continue.'
                : balance
                ? 'Paid from your store balance.'
                : 'We never see your card details.',
            textAlign: TextAlign.center,
            style: unticked
                ? AppType.caption.copyWith(fontWeight: FontWeight.w600, color: colors.danger)
                : AppType.caption.copyWith(color: colors.inkFaint),
          ),
        ),
      ),
      child: LoadingSwap(
        ready: open != null,
        waiting: const _ReviewBones(),
        child: open == null
            ? const SizedBox.shrink()
            : Column(
                children: [
                  _PriceLock(open.checkout.expiresAt),
                  Expanded(
                    // What is on its way cannot be changed any more.
                    child: AbsorbPointer(absorbing: open.payment is PaymentSending, child: _content(open)),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _content(CheckoutOpen open) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 12, AppPage.side, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onSeeStatus case final onSeeStatus?) ...[
          InfoStrip(
            'You already opened a payment page for this order. If you paid there, do not pay again.',
            action: LinkButton('See the payment', onTap: onSeeStatus),
          ),
          const SizedBox(height: 12),
        ],
        _OrderCard(open.checkout, art: checkoutArt(widget.art, open.checkout)),
        const _Heading('Payment method'),
        _WaysToPay(open, onChoose: _checkout.choose, onRestart: () => widget.onRestart(open.restart)),
        _Agreements(
          open,
          attempt: _attempt,
          boxes: _boxes,
          onAccept: _checkout.accept,
          onMarketing: _checkout.setMarketing,
        ),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
    child: Semantics(header: true, child: Text(title, style: AppType.subheading)),
  );
}

/// How long the price is kept. It counts every second for the eye; a screen reader hears it only near the end.
class _PriceLock extends ConsumerWidget {
  const _PriceLock(this.expiresAt);

  final DateTime expiresAt;

  static const _spokenMinutes = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final left = ref.watch(countdownProvider(expiresAt));
    final minutes = (left + 59) ~/ 60;
    return Semantics(
      container: true,
      liveRegion: minutes <= _spokenMinutes,
      label: switch (minutes) {
        0 => 'The price lock has ended',
        1 => 'Price locked for less than a minute',
        _ => 'Price locked for about $minutes minutes',
      },
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 38),
        margin: const EdgeInsets.fromLTRB(AppPage.side, 2, AppPage.side, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: colors.accentSoft, borderRadius: BorderRadius.circular(12)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIcon(LucideIcons.timer, size: 16, color: colors.accentInk),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                left == 0 ? 'The price lock has ended' : 'Price locked for ${clockText(left)}',
                style: AppType.smallStrong.tabular.copyWith(color: colors.accentInk),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard(this.checkout, {required this.art});

  final Checkout checkout;
  final ServiceArt art;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Checkout(:service, :display, :imei, :quantity, :currency) = checkout;
    final colors = context.colors;
    final taxed = !display.tax.isZero;
    // An account knows its own address; a guest typed it a moment ago.
    final guest = ref.watch(checkoutBuyerProvider)?.accountId == null;
    return ValueCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      head: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ServiceHead(art: art, name: service.name, note: deliverySentence(service.deliveryTime) ?? ''),
      ),
      rows: [
        if (imei != null && imei.isNotEmpty) ValueRow('IMEI', imei),
        if (guest) ValueRow('Email', checkout.email),
        if (quantity > 1) ValueRow('Quantity', formatNumber(quantity)),
        if (taxed) ...[
          ValueRow('Price', moneyText(ref, display.net)),
          ValueRow('Tax (${formatPercent(checkout.taxRate)})', moneyText(ref, display.tax)),
        ],
        if (currency != accountCurrency) ValueRow('Exchange rate', '1 USD = ${_plain(checkout.fxRate)} $currency'),
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              children: [
                Text.rich(
                  TextSpan(
                    text: 'Total to pay',
                    children: [
                      if (!taxed)
                        TextSpan(
                          text: ', no tax',
                          style: AppType.small.copyWith(color: colors.inkFaint),
                        ),
                    ],
                  ),
                  style: AppType.body.copyWith(color: colors.inkSoft),
                ),
                Text(moneyText(ref, display.gross), style: AppType.total.tabular),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// `0.80185000` as "0.80185".
  static String _plain(DecimalValue rate) {
    final text = '$rate';
    return text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
  }
}

class _WaysToPay extends ConsumerWidget {
  const _WaysToPay(this.open, {required this.onChoose, required this.onRestart});

  final CheckoutOpen open;
  final ValueChanged<PaymentChoice> onChoose;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final methods = open.checkout.paymentMethods;
    final hasBalance = open.balance is! BalanceHidden;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasBalance || methods.isNotEmpty)
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Payment method',
            child: RowGroup(
              children: [
                if (hasBalance) _balance(context, ref),
                for (final method in methods)
                  RadioRow(
                    title: method.name,
                    note: switch (PaymentPicture.ofShop(method).kind) {
                      PaymentIconKind.crypto => 'Cryptocurrency',
                      _ => 'Secure payment page',
                    },
                    leading: _Tile(method),
                    on: open.choice == GatewayChoice(method.code),
                    onTap: () => onChoose(GatewayChoice(method.code)),
                  ),
              ],
            ),
          ),
        if (open.choice == null)
          Padding(
            padding: EdgeInsets.only(top: hasBalance ? 12 : 0),
            child: InfoStrip(
              'No payment method is available right now. Try again later or contact support.',
              action: LinkButton('Contact support', onTap: () => Go.of(context).to(const AppDestination.support())),
            ),
          ),
      ],
    );
  }

  Widget _balance(BuildContext context, WidgetRef ref) {
    final balance = open.balance;
    final ready = balance is BalanceReady;
    final on = open.choice is BalanceChoice;
    final settings = ref.watch(phoneSettingsProvider);
    // Until the settings are read nobody knows whether it may be seen.
    final hidden = (settings?.hideBalance ?? true) && !ref.watch(balanceShownProvider);
    // The amounts already stand in the row and on the button.
    final note = balance is BalanceInsufficient
        ? 'Your balance is lower than this order.'
        : balance.note(open.checkout.currency);
    final help = switch (balance) {
      BalanceSignIn() => ('Sign in', () => Go.of(context).to(const AppDestination.signIn())),
      BalanceReopen() => ('Start a new checkout', onRestart),
      BalanceFrozen() => ('Contact support', () => Go.of(context).to(const AppDestination.support())),
      BalanceInsufficient() => ('Add funds', () => Go.of(context).to(const AppDestination.addFunds())),
      BalanceReady() || BalanceHidden() => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioRow(
          title: 'Store balance',
          note: balance is BalanceAmounts
              ? 'Available: ${hidden ? '••••••' : moneyText(ref, balance.available)}'
              : null,
          leading: const _WalletTile(),
          on: on,
          onTap: ready ? () => onChoose(const BalanceChoice()) : null,
        ),
        Opening(
          child: note == null || (ready && !on)
              ? null
              : Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, help == null ? 12 : 0),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(note, style: AppType.small.copyWith(color: context.colors.inkSoft)),
                      if (help case (final label, final onTap)) LinkButton(label, onTap: onTap),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

const _tileSize = 42.0;

class _WalletTile extends StatelessWidget {
  const _WalletTile();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: _tileSize,
      height: _tileSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        // The stage would vanish on the dark card.
        color: dark ? colors.sunken : colors.stage,
        borderRadius: BorderRadius.circular(13),
      ),
      child: const AppIcon(LucideIcons.wallet, size: 20, color: AppColors.onStage),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.method);

  final ShopPaymentMethod method;

  @override
  Widget build(BuildContext context) => Plate(size: _tileSize, line: true, child: PaymentPicture.ofShop(method));
}

/// The boxes to tick before the payment. One that is missing says so and gets the focus.
class _Agreements extends StatefulWidget {
  const _Agreements(
    this.open, {
    required this.attempt,
    required this.boxes,
    required this.onAccept,
    required this.onMarketing,
  });

  final CheckoutOpen open;
  final int attempt;
  final FormBoxes boxes;
  final void Function(ConsentPurpose purpose, bool accepted) onAccept;
  final ValueChanged<bool> onMarketing;

  @override
  State<_Agreements> createState() => _AgreementsState();
}

class _AgreementsState extends State<_Agreements> {
  late final _terms = _link('terms');
  late final _privacy = _link('privacy');
  late final _refund = _link('refund');

  TapGestureRecognizer _link(String page) =>
      TapGestureRecognizer()..onTap = () => Go.of(context).to(AppDestination.sitePage(page));

  @override
  void dispose() {
    for (final link in [_terms, _privacy, _refund]) {
      link.dispose();
    }
    super.dispose();
  }

  /// A sentence whose box is [missed] turns red.
  TextSpan _sentence(ConsentPurpose purpose, {required bool missed}) {
    final colors = context.colors;
    final style = missed ? TextStyle(color: colors.danger) : null;
    TextSpan linked(String before, String name, TapGestureRecognizer link) => TextSpan(
      text: before,
      style: style,
      children: [
        TextSpan(
          text: name,
          style: TextStyle(color: colors.accentInk, fontWeight: FontWeight.w600),
          recognizer: link,
        ),
        const TextSpan(text: '.'),
      ],
    );
    TextSpan plain(String text) => TextSpan(text: text, style: style);
    return switch (purpose) {
      ConsentPurpose.terms => linked('I have read and accept the ', 'Terms of service', _terms),
      ConsentPurpose.privacy => linked('I have read the ', 'Privacy policy', _privacy),
      ConsentPurpose.refundPolicy => linked('I accept the ', 'Refund policy', _refund),
      ConsentPurpose.withdrawalWaiver => plain(
        'I want the service to start immediately, and I understand that I lose my right to withdraw once it has started.',
      ),
      ConsentPurpose.marketing || ConsentPurpose.unknown => plain('Send me offers and news by email.'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final CheckoutOpen(:checkout, :accepted, :unticked, :marketing) = widget.open;
    final CheckoutConsent(:requiredPurposes, :granted) = checkout.consent;
    final rows = [
      for (final purpose in requiredPurposes)
        if (purpose != ConsentPurpose.unknown)
          widget.boxes.box(
            purpose.name,
            CheckRow(
              sentence: _sentence(purpose, missed: unticked.contains(purpose)),
              on: accepted.contains(purpose),
              // What the shop has already recorded is not taken back here.
              onChanged: granted.contains(purpose) ? null : (on) => widget.onAccept(purpose, on),
              error: unticked.contains(purpose) ? 'Tick this box to continue.' : null,
              attempt: widget.attempt,
            ),
          ),
      if (!requiredPurposes.contains(ConsentPurpose.marketing) && !granted.contains(ConsentPurpose.marketing))
        CheckRow(
          sentence: const TextSpan(text: 'Send me offers and news by email (optional).'),
          on: marketing,
          onChanged: widget.onMarketing,
        ),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Before you pay'),
        RowGroup(children: rows),
      ],
    );
  }
}

/// The shape of the review.
class _ReviewBones extends StatelessWidget {
  const _ReviewBones();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    physics: NeverScrollableScrollPhysics(),
    padding: EdgeInsets.fromLTRB(AppPage.side, 2, AppPage.side, 24),
    child: Breathing(
      label: 'Loading the checkout',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Bone(height: 38, radius: 12),
          SizedBox(height: 12),
          Surface(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              children: [
                ServiceHeadBones(),
                SizedBox(
                  height: 56,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [Bone(width: 104, height: 12), Bone(width: 76, height: 18)],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 24),
          Bone(width: 142, height: 15),
          SizedBox(height: 14),
          RowBones(count: 3),
        ],
      ),
    ),
  );
}
