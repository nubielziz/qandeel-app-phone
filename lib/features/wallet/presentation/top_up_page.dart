import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/transfer_steps.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/wallet/application/return_check_controller.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/domain/top_up_refusal.dart';
import 'package:imei_hub/features/wallet/presentation/top_up_cancel.dart';

/// What a top-up asks for now. Each has its own cards.
enum _Stage {
  transfer(OrbitStage.pending),
  online(OrbitStage.pending),
  unpayable(OrbitStage.pending),
  review(OrbitStage.processing),
  credited(OrbitStage.completed),
  rejected(OrbitStage.rejected),
  cancelled(OrbitStage.rejected),
  unknown(OrbitStage.pending);

  const _Stage(this.ring);

  /// How far the payment is, as the ring around the picture of its method tells it.
  final OrbitStage ring;
}

/// One top-up of a customer: how to pay it, and what the shop says about the payment.
class TopUpPage extends ConsumerStatefulWidget {
  const TopUpPage(this.id, {super.key, this.returned = false});

  final int id;

  /// Whether the person has just come back from the payment page, so that the payment is followed at once.
  final bool returned;

  @override
  ConsumerState<TopUpPage> createState() => _TopUpPageState();
}

class _TopUpPageState extends ConsumerState<TopUpPage> {
  final _reference = TextEditingController();
  final _referenceFocus = FocusNode();
  final _fileBox = GlobalKey();
  int _attempt = 0;

  /// Whether an online payment is followed: from its payment page on, which can have been opened by the form of the top-up.
  late bool _follows;

  late final UploadSlot _slot = (name: 'top-up-${widget.id}', use: FileUse.document);

  TopUpController get _topUp => ref.read(topUpProvider(widget.id).notifier);

  Uri? get _paymentPage => ref.read(topUpProvider(widget.id)).value?.paymentPage;

  @override
  void initState() {
    super.initState();
    _follows = widget.returned || ref.read(returnCheckProvider(widget.id).exists);
  }

  @override
  void dispose() {
    _reference.dispose();
    _referenceFocus.dispose();
    super.dispose();
  }

  void _follow() {
    final check = returnCheckProvider(widget.id);
    // One that is over, or whose time ran out, does not start again by itself.
    if (ref.read(check.exists)) ref.read(check).isOver ? ref.invalidate(check) : ref.read(check.notifier).checkAgain();
    setState(() => _follows = true);
  }

  Future<void> _check() async {
    await _refresh();
    if (mounted && _paymentPage != null) _follow();
  }

  /// What was refused before no longer counts: the form or the top-up is another one.
  void _forgetRefusal() {
    final receipt = topUpReceiptProvider(widget.id);
    if (ref.read(receipt).failure != null) ref.read(receipt.notifier).reset();
  }

  Future<void> _refresh() {
    _forgetRefusal();
    return refreshOrTell(context, _topUp.refresh);
  }

  Future<void> _send() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final notices = NoticeHost.of(context);
    final upload = ref.read(fileUploadProvider(_slot));
    final sent = await ref
        .read(topUpReceiptProvider(widget.id).notifier)
        .send(fileId: upload is UploadDone ? upload.file.id : null, reference: _reference.text);
    if (!mounted) return;
    if (sent != null) {
      Haptics.success();
      notices.done('Receipt sent');
      return;
    }
    setState(() => _attempt++);
    // The field was locked while the receipt was on its way: it takes the focus once it is open again.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final refused = _refusalsOf(ref.read(topUpReceiptProvider(widget.id)).failure);
    if (refused.containsKey('fileId')) {
      bringIntoView(_fileBox);
    } else if (refused.containsKey('reference')) {
      _referenceFocus.requestFocus();
    }
  }

  /// The sentences of a refused receipt by the box they belong to; null for the whole form.
  static Map<String?, String> _refusalsOf(Failure? failure) => {
    if (failure != null)
      for (final refusal in topUpRefusals(failure, TopUpAction.receipt)) refusal.field: refusal.text,
  };

  static _Stage _stageOf(TopUp topUp) => switch (topUp.status) {
    TopUpStatus.credited => _Stage.credited,
    TopUpStatus.rejected => _Stage.rejected,
    TopUpStatus.cancelled => _Stage.cancelled,
    TopUpStatus.unknown => _Stage.unknown,
    TopUpStatus.inReview => _Stage.review,
    TopUpStatus.awaitingPayment when topUp.awaitsReceipt => _Stage.transfer,
    TopUpStatus.awaitingPayment when topUp.hasReceipt => _Stage.review,
    TopUpStatus.awaitingPayment => topUp.paymentPage == null ? _Stage.unpayable : _Stage.online,
  };

  @override
  Widget build(BuildContext context) {
    final provider = topUpProvider(widget.id);
    // The payment page hides the app: whoever comes back may have paid. A check that runs already starts its time again.
    ref.listen(appActiveProvider, (_, active) {
      if (active && !_follows && _paymentPage != null) _follow();
    });
    if (_follows) {
      // The check reads the top-up itself only at its end, and a payment in review is news already.
      ref.listen(returnCheckProvider(widget.id), (_, check) {
        if (check is PaymentInReview) unawaited(_topUp.refresh());
      });
    }
    final watch = switch (_follows ? ref.watch(returnCheckProvider(widget.id)) : null) {
      null || TopUpNotAvailable() => PaymentWatch.off,
      CheckTimedOut() => PaymentWatch.over,
      // What came of the payment shows as soon as the top-up itself is read again.
      _ => PaymentWatch.on,
    };
    final value = ref.watch(provider);
    final receipt = ref.watch(topUpReceiptProvider(widget.id));
    final topUp = value.value;
    final stage = topUp == null ? null : _stageOf(topUp);
    final refusals = _refusalsOf(receipt.failure);
    final reference = receipt.failure == null ? null : failureReference(receipt.failure!);
    final bar = switch (stage) {
      _Stage.transfer => SendReceiptBar(
        slot: _slot,
        busy: receipt.isRunning,
        onSend: _send,
        refusal: refusals[null],
        reference: reference,
      ),
      _Stage.online => OnlinePaymentBar(page: topUp!.paymentPage!, onOpened: _follow, onCheck: _check),
      _Stage.credited => _ActionBar('Go to your wallet', onTap: () => _go(const AppDestination.wallet())),
      _Stage.rejected ||
      _Stage.cancelled ||
      _Stage.unpayable => _ActionBar('Start a new top-up', onTap: () => _go(const AppDestination.addFunds())),
      _ => null,
    };
    return AppPage(
      bar: TopBar(topUp == null ? 'Top-up' : 'Top-up ${topUp.number}'),
      bottom: Opening(child: bar),
      child: PullToRefresh(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            AppPage.side,
            4,
            AppPage.side,
            24 + (bar == null ? MediaQuery.paddingOf(context).bottom : 0),
          ),
          child: Loaded(
            value,
            waiting: const PaymentBones(label: 'Loading the top-up'),
            onRetry: () => ref.invalidate(provider),
            failure: (failure) => _Unread(failure, onRetry: () => ref.invalidate(provider)),
            builder: (topUp) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PaymentHead(
                  amount: topUp.amount,
                  line: methodLine(topUp.method.name, topUp.method.kind),
                  badge: _badgeOf(stage!),
                  stage: stage.ring,
                  methodId: topUp.method.id,
                  code: topUp.method.code,
                  type: topUp.method.type,
                ),
                const SizedBox(height: 12),
                // The form may be gone by the time its refusal is read: the top-up moved on.
                if (stage != _Stage.transfer)
                  Refusal(refusals[null], reference: reference, padding: const EdgeInsets.only(bottom: 12)),
                PaymentCards(
                  state: stage,
                  children: [
                    ..._cards(topUp, stage, watch, refusals, sending: receipt.isRunning),
                    if (_factsOf(topUp) case final facts when facts.isNotEmpty) PaymentFacts(facts),
                    if (stage == _Stage.transfer) TopUpCancel(topUp.id, enabled: !receipt.isRunning),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The money is where the person came from: the page behind this one is no longer of use.
  void _go(AppDestination destination) => Go.of(context).to(destination, replace: true);

  static StateBadge _badgeOf(_Stage stage) => switch (stage) {
    _Stage.transfer ||
    _Stage.online ||
    _Stage.unpayable => const StateBadge('Awaiting payment', tone: Tone.warning, icon: LucideIcons.clock),
    _Stage.review => const StateBadge('In review', tone: Tone.accent, icon: LucideIcons.hourglass),
    _Stage.credited => const StateBadge('Credited', tone: Tone.success, icon: LucideIcons.circleCheck),
    _Stage.rejected => const StateBadge.rejected(),
    _Stage.cancelled => const StateBadge('Cancelled', icon: LucideIcons.ban),
    _Stage.unknown => const StateBadge('Unknown', icon: LucideIcons.circleQuestionMark),
  };

  List<Widget> _cards(
    TopUp topUp,
    _Stage stage,
    PaymentWatch watch,
    Map<String?, String> refusals, {
    required bool sending,
  }) {
    final instructions = topUp.instructionsToShow ?? '';
    return switch (stage) {
      _Stage.transfer => [
        TransferStep(
          number: 1,
          title: 'Send the amount',
          text: instructions.isEmpty
              ? 'Make the transfer, and keep its receipt.'
              : 'Make the transfer with these details.',
          child: instructions.isEmpty
              ? LinkButton('Ask support for the transfer details', onTap: _support)
              : TransferDetails(instructions),
        ),
        ReceiptStep(
          number: 2,
          slot: _slot,
          reference: _reference,
          focus: _referenceFocus,
          box: _fileBox,
          fileError: refusals['fileId'],
          referenceError: refusals['reference'],
          attempt: _attempt,
          enabled: !sending,
          onChanged: _forgetRefusal,
        ),
      ],
      _Stage.online => [OnlinePaymentCard(watch, outcome: 'Your balance is credited')],
      _Stage.unpayable => const [
        StateCard(
          icon: LucideIcons.unlink,
          title: 'The payment page is not available any more',
          text: 'If you did not finish paying, start a new top-up.',
        ),
      ],
      _Stage.review => [
        if (topUp.method.kind == MethodKind.automatic)
          const StateCard(
            icon: LucideIcons.hourglass,
            tone: Tone.accent,
            title: 'Payment received',
            text: 'Your balance is credited as soon as the payment is confirmed. We will email you when it is done.',
          )
        else
          const StateCard(
            icon: LucideIcons.hourglass,
            tone: Tone.accent,
            title: 'We are checking your receipt',
            text: 'Your balance is credited when it is approved, and we will email you either way.',
          ),
      ],
      _Stage.credited => [
        StateCard(
          icon: LucideIcons.circleCheck,
          tone: Tone.success,
          title: 'Added to your balance',
          text: switch (topUp.creditedAt) {
            final credited? =>
              '${moneyText(ref, topUp.netAmount)} was added to your balance on ${formatDate(credited)}.',
            null => '${moneyText(ref, topUp.netAmount)} was added to your balance.',
          },
        ),
      ],
      _Stage.rejected => [
        StateCard(
          icon: LucideIcons.circleX,
          tone: Tone.danger,
          title: 'This top-up was rejected',
          text: 'Nothing was added to your balance.',
          note: switch (topUp.rejectionReason) {
            final reason? when reason.isNotEmpty => StaffNote('Reason', reason),
            _ => null,
          },
          action: LinkButton('Contact support', onTap: _support),
        ),
      ],
      _Stage.cancelled => const [
        StateCard(
          icon: LucideIcons.ban,
          title: 'This top-up was cancelled',
          text: 'Nothing was added to your balance.',
        ),
      ],
      _Stage.unknown => [
        StateCard(
          icon: LucideIcons.circleQuestionMark,
          title: 'This app does not know the state of this top-up',
          text: 'Update the app, or ask support about it.',
          action: LinkButton('Contact support', onTap: _support),
        ),
      ],
    };
  }

  /// What the head does not say: without a fee the whole amount arrives.
  List<PaymentFact> _factsOf(TopUp topUp) {
    final open = topUp.status == TopUpStatus.awaitingPayment && !topUp.hasReceipt;
    return [
      // The title cuts a long number in a large text.
      if (context.largeText) (name: 'Number', value: topUp.number),
      if (!open) (name: 'Created', value: formatDate(topUp.createdAt)),
      if (topUp.reference case final reference? when reference.isNotEmpty) (name: 'Reference', value: reference),
      if (!topUp.fee.isZero) ...[
        (name: 'Fee', value: moneyText(ref, topUp.fee)),
        if (topUp.status case TopUpStatus.awaitingPayment || TopUpStatus.inReview)
          (name: 'Will be added to your balance', value: moneyText(ref, topUp.netAmount))
        else if (topUp.status == TopUpStatus.credited)
          (name: 'Added to your balance', value: moneyText(ref, topUp.netAmount)),
      ],
    ];
  }

  void _support() => Go.of(context).to(const AppDestination.newTicket());
}

/// The one thing that comes after a top-up that is over.
class _ActionBar extends StatelessWidget {
  const _ActionBar(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BottomBar(
    child: SizedBox(
      width: double.infinity,
      child: AppButton(label, onTap: onTap),
    ),
  );
}

/// The top-up could not be read, or the account has none with this number.
class _Unread extends StatelessWidget {
  const _Unread(this.failure, {required this.onRetry});

  final Object failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => switch (failure) {
    ApiFailure(status: 404) => StageMessage(
      icon: LucideIcons.searchX,
      title: 'We could not find this top-up',
      text: 'The link may belong to another account.',
      actions: [
        AppButton(
          'Go to your wallet',
          kind: ButtonKind.stage,
          onTap: () => Go.of(context).to(const AppDestination.wallet(), replace: true),
        ),
      ],
    ),
    _ => FailureMessage(failure, onRetry: onRetry),
  };
}
