import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/calm.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/invoices/domain/invoice_rules.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/top_up_refusal.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_draft.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_head.dart';
import 'package:imei_hub/features/wallet/presentation/add_funds_methods.dart';

/// Adds funds to the wallet. A merchant gets an invoice to pay, a customer a top-up; both type an amount and choose how to pay.
class AddFundsPage extends ConsumerStatefulWidget {
  const AddFundsPage({super.key});

  @override
  ConsumerState<AddFundsPage> createState() => _AddFundsPageState();
}

class _AddFundsPageState extends ConsumerState<AddFundsPage> with LeavesOnce {
  /// With less than this under the amount, for a large text with a refusal below, the head scrolls away with the page.
  static const _leastRoom = 200.0;

  /// The names the API gives them in a refusal.
  static const _amountField = 'amount';
  static const _methodField = 'gatewayId';

  String _typed = '';

  /// The id of the method the person chose.
  int? _chosen;

  /// Counts the tries to send: a refusal shakes and comes into view once for each.
  int _attempt = 0;

  /// The fields that changed since the last try: what was said about them no longer holds.
  final _changed = <String>{};

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider);
    // Signed out in the middle: the app leaves the page.
    if (account == null) return const AppPage(child: SizedBox.shrink());
    final merchant = account.family.isMerchant;
    final ActionState<Object> form = merchant ? ref.watch(invoiceFormProvider) : ref.watch(topUpFormProvider);
    final methods = ref.watch(paymentMethodsProvider);
    final wallet = merchant ? null : ref.watch(walletProvider);
    // Once sent, the page only waits to be left: what the answer changed in the wallet is not said here.
    final busy = form.isRunning || form is ActionDone;
    final message = busy ? null : _messageInstead(methods, wallet);
    return PageSwap(
      child: message != null
          ? AppPage(
              key: const ValueKey('message'),
              bar: const TopBar('Add funds', close: true),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppPage.side,
                  8,
                  AppPage.side,
                  MediaQuery.viewPaddingOf(context).bottom + AppPage.side,
                ),
                child: message,
              ),
            )
          : _form(
              form,
              methods.value,
              switch (wallet?.value) {
                final RetailWallet wallet => wallet,
                _ => null,
              },
              merchant: merchant,
              busy: busy,
            ),
    );
  }

  /// What the page says where nothing can be added, or null.
  Widget? _messageInstead(AsyncValue<List<PaymentMethod>> methods, AsyncValue<Wallet>? wallet) {
    void open(AppDestination destination, {bool replace = false}) => Go.of(context).to(destination, replace: replace);
    final toWallet = AppButton(
      'Back to wallet',
      kind: ButtonKind.stage,
      onTap: () => open(const AppDestination.wallet(), replace: true),
    );
    if (wallet?.value case final RetailWallet wallet) {
      if (!wallet.isEnabled) {
        return StageMessage(
          icon: LucideIcons.wallet,
          title: 'Adding funds is paused',
          text:
              'The store balance is switched off at the moment, so funds cannot be added. '
              'Any balance you already have is kept.',
          actions: [toWallet],
        );
      }
      if (wallet.limits.topUpsLeftToday <= 0) {
        return StageMessage(
          icon: LucideIcons.clock,
          title: "You have reached today's limit",
          text: 'The limit counts the top-ups of the last 24 hours. You can add funds again later.',
          actions: [toWallet],
        );
      }
      if (!wallet.limits.room.isPositive) {
        return StageMessage(
          icon: LucideIcons.wallet,
          title: 'Your balance is at its limit',
          text:
              'Your balance and your waiting top-ups already reach the most your wallet can hold. '
              'Spend some of it first.',
          actions: [toWallet],
        );
      }
    }
    if ((methods.hasValue ? null : methods.error) ?? (wallet == null || wallet.hasValue ? null : wallet.error)
        case final failure?) {
      return FailureMessage(
        failure,
        onRetry: () {
          if (!methods.hasValue) ref.invalidate(paymentMethodsProvider);
          if (wallet != null && !wallet.hasValue) ref.invalidate(walletProvider);
        },
      );
    }
    if (methods.value?.isEmpty ?? false) {
      return StageMessage(
        icon: LucideIcons.landmark,
        title: 'No payment methods are available',
        text: wallet == null
            ? 'Top-ups are not set up for your account yet. Contact support to add funds.'
            : 'There is no way to add funds right now. Try again later or contact support.',
        actions: [
          AppButton('Contact support', kind: ButtonKind.stage, onTap: () => open(const AppDestination.support())),
        ],
      );
    }
    return null;
  }

  Widget _form(
    ActionState<Object> form,
    List<PaymentMethod>? methods,
    RetailWallet? wallet, {
    required bool merchant,
    required bool busy,
  }) {
    final onHold = wallet?.frozenAt != null;
    final ready = methods != null && (merchant || wallet != null);
    final method = ready
        ? methods.where((method) => method.id == _chosen && method.isUsable(walletOnHold: onHold)).firstOrNull ??
              preselectedMethod(methods, walletOnHold: onHold)
        : null;
    final draft = FundsDraft(typed: _typed, method: method, wallet: wallet?.limits);
    final failure = form.failure;
    final refused = {
      if (failure != null)
        for (final refusal
            in merchant
                ? invoiceCreateRefusals(failure, method: method)
                : topUpRefusals(failure, TopUpAction.create, method: method, limits: wallet?.limits))
          refusal.field: refusal.text,
    };
    final ofForm = refused[null];
    final ofAmount = _changed.contains(_amountField) ? null : refused[_amountField];
    final ofMethod = _changed.contains(_methodField) ? null : refused[_methodField];

    // A short phone keeps its room for the keys, so that the amount stays in sight.
    final short = AddFundsHead.isShort(context);
    final around = short ? 12.0 : AppPage.side;

    void type(String typed) {
      if (busy) return;
      setState(() {
        _typed = typed;
        _changed.add(_amountField);
      });
    }

    Future<void> choose() async {
      if (busy || methods == null) return;
      final chosen = await chooseMethod(context, methods, chosen: method, onHold: onHold);
      if (chosen == null || !mounted) return;
      setState(() {
        _chosen = chosen.id;
        // The limits of the amount follow the method.
        _changed.addAll(const [_methodField, _amountField]);
      });
    }

    return AppPage(
      key: const ValueKey('form'),
      bottom: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Refusal(
              ofForm,
              reference: ofForm == null ? null : failureReference(failure!),
              padding: const EdgeInsets.only(bottom: 12),
              action:
                  failure != null &&
                      (failure.leavesDoubt ||
                          const [ApiCodes.conflict, ApiCodes.idempotencyKeyReused].contains(failure.code))
                  ? _WayOut(merchant: merchant)
                  : null,
            ),
            // Going on after a refusal can mean one more: only once it could be read.
            Calm(
              signal: failure,
              child: AppButton(
                ready && !draft.isInRange ? draft.hint : 'Continue',
                busy: busy,
                onTap: ready && draft.isInRange ? () => _send(method, wallet, merchant: merchant) : null,
              ),
            ),
          ],
        ),
      ),
      child: CustomScrollView(
        // The page is short: every part stays, so that a refused one can be brought back into view.
        scrollCacheExtent: const ScrollCacheExtent.viewport(4),
        slivers: [
          SliverLayoutBuilder(
            builder: (context, room) => SliverResizingHeader(
              minExtentPrototype: SizedBox(
                height: room.viewportMainAxisExtent < AddFundsHead.lowHeight(context) + _leastRoom
                    ? 0
                    : AddFundsHead.lowHeight(context),
              ),
              child: _Refused(
                isHead: true,
                attempt: ofAmount == null ? null : _attempt,
                child: AddFundsHead(
                  draft: draft,
                  waiting: !ready,
                  error: ofAmount,
                  attempt: _attempt,
                  onQuick: (amount) => type(FundsDraft.typedFor(amount)),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(AppPage.side, short ? 10 : 14, AppPage.side, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (onHold) ...[const _HoldNotice(), const SizedBox(height: 12)],
                  LoadingSwap(
                    ready: ready,
                    waiting: const MethodCardBones(),
                    child: _Refused(
                      // The first one that was wrong comes into view, and that is the amount.
                      attempt: ofMethod == null || refused.containsKey(_amountField) ? null : _attempt,
                      child: Shake(
                        signal: ofMethod == null ? null : _attempt,
                        child: MethodCard(method, onChange: ready && methods.length > 1 ? choose : null),
                      ),
                    ),
                  ),
                  Remark(error: ofMethod, padding: const EdgeInsets.fromLTRB(4, 8, 4, 0)),
                  Padding(
                    padding: EdgeInsets.fromLTRB(4, short ? 10 : 12, 4, 0),
                    child: _Estimate(ready ? draft : null),
                  ),
                ],
              ),
            ),
          ),
          SliverLayoutBuilder(
            builder: (context, room) => SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: AppPage.side, vertical: around),
              sliver: SliverToBoxAdapter(
                child: NoticeFloor(
                  onBar: true,
                  child: Keypad(
                    // The keys take the room that is left on the screen, as far as a finger finds them well.
                    keyHeight: ((room.viewportMainAxisExtent - room.precedingScrollExtent - 2 * around - 3 * 8) / 4)
                        .clamp(48, 88),
                    onDigit: (digit) => type(FundsDraft.after(_typed, digit)),
                    onPoint: () => type(FundsDraft.after(_typed, '.')),
                    onDelete: () => type(_typed.isEmpty ? '' : _typed.substring(0, _typed.length - 1)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _send(PaymentMethod? method, RetailWallet? wallet, {required bool merchant}) async {
    setState(() {
      _attempt++;
      _changed.clear();
    });
    final (place, isPageMissing) = merchant ? await _invoice(method) : await _topUp(method, wallet!);
    if (place == null || !mounted) return;
    leave(() {
      if (isPageMissing) {
        NoticeHost.of(context).problem('The payment page could not be opened. Try again from here.');
      }
      Go.of(context).to(place, replace: true);
    });
  }

  /// Where the new invoice is shown, and whether its payment page did not open; null when there is none.
  Future<(AppDestination?, bool)> _invoice(PaymentMethod? method) async {
    final start = await ref.read(invoiceFormProvider.notifier).send(method: method, amount: _typed);
    return (
      start == null ? null : AppDestination.invoice(start.detail.invoice.id),
      switch (start) {
        InvoicePaymentNotOpened() => true,
        InvoiceCreated() || InvoicePaymentOpened() || null => false,
      },
    );
  }

  Future<(AppDestination?, bool)> _topUp(PaymentMethod? method, RetailWallet wallet) async {
    final start = await ref.read(topUpFormProvider.notifier).send(wallet: wallet, method: method, amount: _typed);
    return (
      start == null ? null : AppDestination.topUp(start.topUp.id),
      switch (start) {
        TopUpPaymentNotOpened() => true,
        TopUpCreated() || TopUpPaymentOpened() || null => false,
      },
    );
  }
}

/// Scrolls [child] into view when it was refused, which can be out of sight on a small phone.
class _Refused extends StatefulWidget {
  const _Refused({required this.attempt, required this.child, this.isHead = false});

  /// The try that refused it, or null.
  final int? attempt;
  final Widget child;

  /// Whether this is the head, which is always in view but may be closed: the top of the page opens it.
  final bool isHead;

  @override
  State<_Refused> createState() => _RefusedState();
}

class _RefusedState extends State<_Refused> {
  @override
  void didUpdateWidget(_Refused old) {
    super.didUpdateWidget(old);
    if (widget.attempt == null || widget.attempt == old.attempt) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final duration = context.motion(Motion.change);
      if (widget.isHead) {
        final position = Scrollable.of(context).position;
        if (duration == Duration.zero) return position.jumpTo(0);
        unawaited(position.animateTo(0, duration: duration, curve: Motion.changeCurve));
        return;
      }
      for (final edge in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        unawaited(
          Scrollable.ensureVisible(context, duration: duration, curve: Motion.changeCurve, alignmentPolicy: edge),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// What the fee takes and what arrives.
class _Estimate extends ConsumerWidget {
  const _Estimate(this.draft);

  /// Null while the methods are being read: the line only keeps its place.
  final FundsDraft? draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final style = AppType.small.tabular.copyWith(color: colors.inkSoft);
    final draft = this.draft;
    if (draft == null) return Text('', style: style);
    final estimate = draft.estimate;
    if (estimate == null) return Text('Choose a payment method to see its fee.', style: style);
    Widget part(String name, Money amount) => Text.rich(
      TextSpan(
        text: '$name ',
        children: [
          TextSpan(
            text: moneyText(ref, amount),
            style: AppType.smallStrong.tabular.copyWith(color: colors.ink),
          ),
        ],
      ),
      style: style,
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      children: [part('Fee (estimate)', estimate.fee), part('Added to your wallet', estimate.net)],
    );
  }
}

/// Says why online methods cannot be chosen now.
class _HoldNotice extends StatelessWidget {
  const _HoldNotice();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your balance is on hold', style: AppType.smallStrong.copyWith(color: colors.warning)),
                  const SizedBox(height: 2),
                  Text(
                    'Online payment is not available while your balance is on hold. A bank transfer still works.',
                    style: AppType.small.copyWith(color: colors.inkSoft),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Leads from "too many unpaid ones", and from a payment nobody knows was created, to where they are.
class _WayOut extends StatelessWidget {
  const _WayOut({required this.merchant});

  final bool merchant;

  @override
  Widget build(BuildContext context) => LinkButton(
    merchant ? 'Open your invoices' : 'Open wallet',
    icon: LucideIcons.arrowRight,
    color: context.colors.danger,
    onTap: () => Go.of(context).to(merchant ? const AppDestination.invoices() : const AppDestination.wallet()),
  );
}
