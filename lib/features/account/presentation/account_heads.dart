import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/restore_button.dart';
import 'package:imei_hub/app/ui/common/times.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/shares_bar.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_dashboard.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

const _title = 'Account';
const _side = AppPage.side;

/// The person or the company, with the numbers of a merchant's orders.
class AccountHead extends StatelessWidget {
  const AccountHead(this.account, {super.key});

  final AccountProfile account;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final merchant = account.family.isMerchant;
    final named = account.name.isNotEmpty;
    // Large text wraps as often as it needs: the head scrolls.
    final (lines, overflow) = context.largeText ? (null, null) : (2, TextOverflow.ellipsis);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TopBar(
          _title,
          color: AppColors.onStage,
          actions: [AccountBell(color: AppColors.onStage)],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(_side, 10, _side, 0),
          child: Row(
            children: [
              Initials(account.name, size: 66, ground: colors.primary, ink: AppColors.onPrimary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      named ? account.name : account.email,
                      maxLines: lines,
                      overflow: overflow,
                      style: AppType.serviceTitle,
                    ),
                    if (named)
                      Text(
                        account.email,
                        maxLines: lines,
                        overflow: overflow,
                        style: AppType.small.copyWith(color: colors.stageInkSoft),
                      ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _Mark(merchant ? 'Merchant' : 'Retail'),
                        _Mark('Since ${monthAndYear(account.createdAt)}'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(_side, 16, _side, 0),
          child: AppButton(
            'Edit profile',
            icon: LucideIcons.pencil,
            kind: ButtonKind.stageQuiet,
            small: true,
            corners: 14,
            style: AppType.bodyStrong,
            onTap: () => Go.of(context).to(const AppDestination.settings()),
          ),
        ),
        if (merchant)
          const Padding(padding: EdgeInsets.fromLTRB(8, 18, 8, 18), child: _OrderNumbers())
        else
          const SizedBox(height: 22),
      ],
    );
  }
}

/// A small word on the dark head.
class _Mark extends StatelessWidget {
  const _Mark(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: AppColors.stageMark, borderRadius: BorderRadius.circular(12)),
    child: Text(label, style: AppType.captionStrong),
  );
}

/// How many orders a merchant has at each status. Every number leads to the orders.
class _OrderNumbers extends ConsumerWidget {
  const _OrderNumbers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void retry() => ref.read(orderDashboardProvider.notifier).refresh();
    return Loaded<OrderDashboard>(
      ref.watch(orderDashboardProvider),
      waiting: const Breathing(label: 'Loading your order numbers', child: _Numbers(null)),
      onRetry: retry,
      failure: (_) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: _side - 8),
        child: Column(
          children: [
            Text(
              'Your order numbers could not be read.',
              textAlign: TextAlign.center,
              style: AppType.small.copyWith(color: context.colors.stageInkSoft),
            ),
            LinkButton('Try again', onTap: retry, color: AppColors.onStage),
          ],
        ),
      ),
      builder: (dashboard) => _Numbers(dashboard.counts),
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers(this.counts);

  /// The colours of the states, on the bar and before the names of its figures.
  static const _completed = AppColors.markDone;
  static const _processing = AppColors.gold;
  static const _rejected = AppColors.markRefused;

  /// Null while they are being read: grey shapes keep their place.
  final OrderCounts? counts;

  @override
  Widget build(BuildContext context) {
    final counts = this.counts;
    final rejected = counts?.rejected ?? 0;
    final pending = context.colors.stageInkSoft;
    final cells = [
      _Number('Total orders', counts?.total),
      _Number('Processing', counts?.processing, running: true, share: _processing),
      _Number('Completed', counts?.completed, share: _completed),
      _Number(
        'Pending',
        counts?.pending,
        share: pending,
        note: rejected == 0 ? null : (text: '${formatNumber(rejected)} rejected', share: _rejected),
      ),
    ];
    final inRow = context.largeText ? 2 : 4;
    return Column(
      children: [
        if (counts == null || counts.total > 0) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _side - 8),
            child: counts == null
                ? const Bone(height: 10, onStage: true)
                : SharesBar([
                    (counts.completed, _completed),
                    (counts.processing, _processing),
                    (counts.pending, pending),
                    (counts.rejected, _rejected),
                  ]),
          ),
          const SizedBox(height: 14),
        ],
        for (var start = 0; start < cells.length; start += inRow) ...[
          if (start > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, cell) in cells.skip(start).take(inRow).indexed) ...[
                  if (index > 0) const SizedBox(width: 1, child: ColoredBox(color: AppColors.stageMark)),
                  Expanded(child: cell),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Number extends StatelessWidget {
  const _Number(this.label, this.count, {this.running = false, this.share, this.note});

  final String label;
  final int? count;

  /// Gold stands for what is running now.
  final bool running;

  /// The colour of the number on the bar.
  final Color? share;
  final ({String text, Color share})? note;

  /// A name, with the dot of its share before it.
  static Widget _named(String text, Color? share, TextStyle style) {
    final name = Text(text, textAlign: TextAlign.center, style: style);
    if (share == null) return name;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 5,
      children: [
        ShareDot(share),
        Flexible(child: name),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final soft = context.colors.stageInkSoft;
    final count = this.count;
    return Pressable(
      onTap: count == null ? null : () => Go.of(context).to(const AppDestination.orders()),
      radius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.topCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: context.lineOf(AppType.total),
              child: count == null
                  ? const Center(child: Bone(width: 34, height: 16, onStage: true))
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatNumber(count),
                        style: AppType.total.tabular.copyWith(color: running && count > 0 ? AppColors.gold : null),
                      ),
                    ),
            ),
            _named(label, share, AppType.caption.copyWith(color: soft)),
            if (note case (:final text, :final share))
              _named(text, share, AppType.tiny.copyWith(fontWeight: FontWeight.w400, color: soft)),
          ],
        ),
      ),
    );
  }
}

/// The head of a visitor: what an account is for, and the way to one.
class VisitorHead extends StatelessWidget {
  const VisitorHead({super.key});

  @override
  Widget build(BuildContext context) {
    final signIn = AppButton(
      'Sign in',
      kind: ButtonKind.stage,
      onTap: () => Go.of(context).to(const AppDestination.signIn()),
    );
    final signUp = AppButton(
      'Create account',
      kind: ButtonKind.stageQuiet,
      onTap: () => Go.of(context).to(const AppDestination.signUp()),
    );
    return _CentredHead(
      icon: LucideIcons.userRound,
      title: 'Your GSM services,\nin one account',
      text: 'Sign in to order, track and manage your wallet.',
      child: context.largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [signIn, const SizedBox(height: 10), signUp],
            )
          : Row(
              children: [
                Expanded(child: signIn),
                const SizedBox(width: 10),
                Expanded(child: signUp),
              ],
            ),
    );
  }
}

/// The head while a session is stored but its account cannot be read. Nothing is lost: another try brings it back.
class UnreachableHead extends StatelessWidget {
  const UnreachableHead(this.failure, {super.key});

  final Failure failure;

  @override
  Widget build(BuildContext context) => _CentredHead(
    icon: unreachableIcon(failure),
    title: 'Your account could not be read',
    text: failureText(failure),
    reference: failureReference(failure),
    child: const RestoreButton(),
  );
}

/// The head while the app still looks for a stored session.
class WaitingHead extends StatelessWidget {
  const WaitingHead({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TopBar(_title, color: AppColors.onStage),
      Padding(
        padding: EdgeInsets.fromLTRB(_side, 10, _side, 24),
        child: Breathing(
          label: 'Loading your account',
          child: Row(
            children: [
              Bone(width: 66, height: 66, onStage: true),
              SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Bone(width: 168, height: 18, onStage: true),
                  SizedBox(height: 10),
                  Bone(width: 124, height: 12, onStage: true),
                ],
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// An icon in a circle, a title and a sentence in the middle, and what to do under them.
class _CentredHead extends StatelessWidget {
  const _CentredHead({
    required this.icon,
    required this.title,
    required this.text,
    required this.child,
    this.reference,
  });

  final LucideIcon icon;
  final String title;
  final String text;
  final String? reference;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final soft = context.colors.stageInkSoft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TopBar(_title, color: AppColors.onStage),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
          child: Column(
            children: [
              Container(
                width: 76,
                height: 76,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.stageQuiet, shape: BoxShape.circle),
                child: AppIcon(icon, size: 34, stroke: 1.8, color: AppColors.onStage),
              ),
              const SizedBox(height: 14),
              Semantics(
                header: true,
                child: Text(title, textAlign: TextAlign.center, style: AppType.title),
              ),
              const SizedBox(height: 6),
              Text(
                text,
                textAlign: TextAlign.center,
                style: AppType.body.copyWith(color: soft),
              ),
              if (reference case final reference?) ...[
                const SizedBox(height: 6),
                Text(
                  reference,
                  textAlign: TextAlign.center,
                  style: AppType.caption.copyWith(color: soft),
                ),
              ],
            ],
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(_side, 20, _side, 24), child: child),
      ],
    );
  }
}
