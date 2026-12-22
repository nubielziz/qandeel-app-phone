import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/checkout/application/checkout_problem.dart';
import 'package:material_ui/material_ui.dart';

/// The service that is bought: its picture, its name and one line about it.
class ServiceHead extends StatelessWidget {
  const ServiceHead({required this.art, required this.name, super.key, this.note = ''});

  final ServiceArt art;
  final String name;

  /// Empty shows nothing.
  final String note;

  static const _size = 52.0;

  /// In this frame a logo keeps a wider margin than the one of the plate.
  static const _logoShare = 0.76;

  @override
  Widget build(BuildContext context) {
    final image = art.picture(width: _size);
    final picture = Plate(
      size: _size,
      line: true,
      fills: art.fills,
      child: art.fills ? image : FractionallySizedBox(widthFactor: _logoShare, heightFactor: _logoShare, child: image),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(name, style: AppType.bodyStrong.copyWith(height: 20 / 15)),
        if (note.isNotEmpty) Text(note, style: AppType.small.copyWith(color: context.colors.inkFaint)),
      ],
    );
    // Beside a large text the picture would leave no room for the name.
    if (context.largeText) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [picture, words]);
    }
    return Row(
      children: [
        picture,
        const SizedBox(width: 12),
        Expanded(child: words),
      ],
    );
  }
}

/// The shape of a [ServiceHead].
class ServiceHeadBones extends StatelessWidget {
  const ServiceHeadBones({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    children: [
      Bone(width: ServiceHead._size, height: ServiceHead._size, radius: 15),
      SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Bone(height: 12),
            SizedBox(height: 10),
            FractionallySizedBox(widthFactor: 0.5, child: Bone(height: 10)),
          ],
        ),
      ),
    ],
  );
}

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

/// How long the delivery takes, as a sentence. The time comes from staff, so it is not always a number.
String deliverySentence(String time) => switch (time.trim()) {
  '' => '',
  final time when time.startsWith(RegExp(r'\d')) => 'Delivered within $time',
  final time => 'Delivery time: $time',
};

/// The bar with the main button of a step. Why the step was refused opens over the button, and scrolls by itself when its text is
/// large, so that the button never leaves the screen.
class CheckoutBar extends StatelessWidget {
  const CheckoutBar({required this.button, required this.problem, super.key, this.onReopen, this.note});

  /// The most of the screen a refusal takes. The keyboard takes from it first, so that the box that is typed in keeps its room.
  static const _share = 0.36;

  final Widget button;
  final CheckoutProblem? problem;

  /// Starts a new checkout, for the refusals of an open one that ask for it.
  final VoidCallback? onReopen;

  /// Small words under the button.
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final room = MediaQuery.sizeOf(context).height * _share - MediaQuery.viewInsetsOf(context).bottom;
    final problem = this.problem;
    return BottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: math.max(0, room)),
            child: SingleChildScrollView(
              child: Refusal(
                problem?.message,
                reference: problem?.reference,
                action: _wayOut(context, problem?.wayOut),
                padding: const EdgeInsets.only(bottom: 12),
              ),
            ),
          ),
          button,
          if (note case final note?) Padding(padding: const EdgeInsets.only(top: 9), child: note),
        ],
      ),
    );
  }

  Widget? _wayOut(BuildContext context, CheckoutWayOut? wayOut) => switch (wayOut) {
    null => null,
    CheckoutWayOut.signIn => LinkButton('Sign in', onTap: () => Go.of(context).to(const AppDestination.signIn())),
    CheckoutWayOut.support => LinkButton(
      'Contact support',
      onTap: () => Go.of(context).to(const AppDestination.support()),
    ),
    CheckoutWayOut.addFunds => LinkButton('Add funds', onTap: () => Go.of(context).to(const AppDestination.addFunds())),
    CheckoutWayOut.reopen => LinkButton('Start a new checkout', onTap: onReopen),
  };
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

/// The boxes of a form by name, so that the first one that is wrong can be shown and focused.
final class FormBoxes {
  final Map<String, FocusNode> _boxes = {};
  final Map<String, FocusNode> _fields = {};

  /// Stands around one box. It takes no focus itself.
  Widget box(String name, Widget child) => Focus(
    key: ValueKey(name),
    focusNode: _boxes.putIfAbsent(name, () => FocusNode(canRequestFocus: false, skipTraversal: true)),
    child: child,
  );

  /// The focus of a text field that moves it by itself, as the box of an IMEI does.
  FocusNode field(String name) => _fields.putIfAbsent(name, FocusNode.new);

  /// Scrolls the box into view and gives the focus to the control in it.
  void reveal(String name) {
    final box = _boxes[name];
    final context = box?.context;
    if (box == null || context == null) return;
    unawaited(
      Scrollable.ensureVisible(
        context,
        alignment: 0.2,
        duration: context.motion(Motion.change),
        curve: Motion.changeCurve,
      ),
    );
    box.traversalDescendants.firstOrNull?.requestFocus();
  }

  void dispose() {
    for (final node in [..._fields.values, ..._boxes.values]) {
      node.dispose();
    }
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

/// Leaves a page for another one by itself: once, and only while the page is the one on screen. A page that is covered meanwhile
/// leaves as soon as it is seen again.
mixin LeavesOnce<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  VoidCallback? _way;
  bool _left = false;

  /// Whether the page is on its way out, so that it keeps what it shows until it is covered.
  bool get hasLeft => _left;

  void leave(VoidCallback way) {
    if (_left) return;
    _way = way;
    _leave();
  }

  // A state can arrive while the page is being built, when nothing may be opened.
  void _leave() => scheduleMicrotask(() {
    final way = _way;
    if (way == null || !mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _way = null;
    _left = true;
    way();
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Called again when a page above this one closes.
    ModalRoute.isCurrentOf(context);
    if (_way != null) _leave();
  }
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

/// Opens a merchant's order form in place of the page of [context].
void toOrderForm(BuildContext context, int serviceId, {String? imei, int? quantity}) {
  final navigator = Navigator.of(context);
  final route = ModalRoute.of(context);
  Go.of(context).orderAgain(serviceId, imei: imei, quantity: quantity);
  if (route != null && route.isActive && !route.isCurrent) navigator.removeRoute(route);
}
