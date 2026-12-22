import 'dart:async';

import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:material_ui/material_ui.dart';

/// The shape of a [ValueCard].
class ValueRowBones extends StatelessWidget {
  const ValueRowBones({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) => ValueCard(
    rows: [
      for (var i = 0; i < count; i++)
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Bone(width: 104, height: 12), Bone(width: 56, height: 12)],
        ),
    ],
  );
}

/// Why a step was refused, with what helps. [onReopen] starts a new checkout, for the refusals of an open one that ask for it.
Refusal checkoutRefusal(BuildContext context, CheckoutProblem? problem, {VoidCallback? onReopen}) {
  LinkButton lead(String label, AppDestination destination) =>
      LinkButton(label, onTap: () => Go.of(context).to(destination));
  return Refusal(
    problem?.message,
    reference: problem?.reference,
    action: switch (problem?.wayOut) {
      null => null,
      CheckoutWayOut.signIn => lead('Sign in', const AppDestination.signIn()),
      CheckoutWayOut.support => lead('Contact support', const AppDestination.support()),
      CheckoutWayOut.addFunds => lead('Add funds', const AppDestination.addFunds()),
      CheckoutWayOut.reopen => LinkButton('Start a new checkout', onTap: onReopen),
      CheckoutWayOut.services => lead('Browse services', const AppDestination.services()),
    },
  );
}

/// A message that stands in the middle of the page, and scrolls where it does not fit.
class MiddleOfPage extends StatelessWidget {
  const MiddleOfPage({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AppPage.side, 12, AppPage.side, 12 + MediaQuery.viewPaddingOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (room.maxHeight - 24 - MediaQuery.viewPaddingOf(context).bottom).clamp(0, double.infinity),
        ),
        child: Center(child: child),
      ),
    ),
  );
}

/// A merchant account orders at its own price, never through the shop's checkout.
class MerchantMessage extends StatelessWidget {
  const MerchantMessage({required this.onOrder, super.key});

  final VoidCallback onOrder;

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.wallet,
    title: 'The shop checkout is for retail buyers',
    text: 'Your account orders at its own prices and pays from its wallet. Open your order form for this service.',
    actions: [AppButton('Order at your price', kind: ButtonKind.stage, onTap: onOrder)],
  );
}

/// A line that says something about what stands under it.
class InfoStrip extends StatelessWidget {
  const InfoStrip(this.text, {super.key, this.action});

  final String text;

  /// What helps, for example a button that leads to the payment.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: colors.accentSoft, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: AppIcon(LucideIcons.info, size: 18, color: colors.accentInk),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: AppType.smallStrong.copyWith(color: colors.accentInk)),
                  ?action,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Names with their values on one card, with a line between them.
class ValueCard extends StatelessWidget {
  const ValueCard({required this.rows, super.key, this.head, this.padding = const EdgeInsets.fromLTRB(16, 2, 16, 2)});

  /// Stands over the rows, without a line.
  final Widget? head;
  final List<Widget> rows;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Surface(
    padding: padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ?head,
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            ColoredBox(
              color: context.colors.line,
              child: const SizedBox(height: 1, width: double.infinity),
            ),
          ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: row),
        ],
      ],
    ),
  );
}

/// A page of the checkout that only tells why there is nothing to do on it.
class CheckoutMessagePage extends StatelessWidget {
  const CheckoutMessagePage({required this.title, required this.message, super.key});

  final String title;
  final Widget message;

  @override
  Widget build(BuildContext context) => AppPage(
    bar: TopBar(title),
    child: MiddleOfPage(child: message),
  );
}

/// The checkout of a link does not exist, or not any more.
class CheckoutNotFoundMessage extends StatelessWidget {
  const CheckoutNotFoundMessage({super.key});

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.searchX,
    title: 'We could not find this checkout',
    text: 'The link is not valid or is incomplete. Start a new checkout from the service page.',
    actions: [
      AppButton(
        'Browse services',
        kind: ButtonKind.stage,
        onTap: () => Go.of(context).to(const AppDestination.services(), replace: true),
      ),
    ],
  );
}

/// Opens the next page of the purchase in place of the page of [context].
void replaceWith(BuildContext context, Widget page) =>
    unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => page)));
