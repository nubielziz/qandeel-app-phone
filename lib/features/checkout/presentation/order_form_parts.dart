import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/orders/application/order_form_state.dart';
import 'package:imei_hub/features/orders/domain/order_refusal.dart';

/// Finds the boxes of the form by the names the API gives them, to lead the person to one that has a message.
final class OrderBoxes {
  final _places = <String, GlobalKey>{};
  final _entries = <String, FocusNode>{};

  GlobalKey placeOf(String box) => _places.putIfAbsent(box, GlobalKey.new);
  FocusNode focusOf(String box) => _entries.putIfAbsent(box, FocusNode.new);

  void show(String box) {
    final place = _places[box]?.currentContext;
    if (place == null) return;
    // Only the form itself scrolls: a page around it stays where it is.
    Scrollable.of(place).position.ensureVisible(
      place.findRenderObject()!,
      alignment: 0.1,
      duration: place.motion(Motion.enter),
      curve: Motion.enterCurve,
    );
    _entries[box]?.requestFocus();
  }

  void dispose() {
    for (final entry in _entries.values) {
      entry.dispose();
    }
  }
}

/// One step of the form: its cards scroll, its button stays, with what the shop said about the last try above it.
class OrderStepFrame extends StatelessWidget {
  const OrderStepFrame({required this.children, required this.button, super.key, this.form});

  /// How much of the screen a refusal may take; it scrolls when a large text needs more. The keyboard takes from it first, so that
  /// the box that is typed in keeps its room.
  static const _refusalShare = 0.36;

  final List<Widget> children;
  final Widget button;
  final OrderFormOpen? form;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Runs again whenever the keyboard moves. The distances inside a page no longer tell its height.
    builder: (context, _) {
      final view = View.of(context);
      final keyboard = view.viewInsets.bottom / view.devicePixelRatio;
      final refusalRoom = math.max<double>(0, MediaQuery.sizeOf(context).height * _refusalShare - keyboard);
      return Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
          BottomBar(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (form case final form?)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: refusalRoom),
                    child: SingleChildScrollView(child: _OrderRefusal(form)),
                  ),
                button,
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// Why the order was not placed, and what helps.
class _OrderRefusal extends ConsumerWidget {
  const _OrderRefusal(this.form);

  final OrderFormOpen form;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refusal = form.refusal;
    final changed = switch (refusal) {
      PriceChanged(:final listed, :final current) =>
        'The price changed from ${moneyText(ref, listed)} to ${moneyText(ref, current)}.',
      _ => null,
    };
    LinkButton lead(String label, AppDestination destination) =>
        LinkButton(label, onTap: () => Go.of(context).to(destination));
    final (sentence, reference, action) = switch (form) {
      OrderFormOpen(:final reloadFailure?) => (
        [?changed, failureText(reloadFailure)].join(' '),
        failureReference(reloadFailure),
        null,
      ),
      _ => switch (refusal) {
        null => (null, null, null),
        PriceChanged() => ('$changed Check the new total, then place the order again.', null, null),
        DuplicateOrder(:final orderId?) => (
          'You already have an open order for this service and input.',
          null,
          lead('View order #$orderId', AppDestination.order('$orderId')),
        ),
        DuplicateOrder() => (
          'You already have an open order for this service and input.',
          null,
          lead('View your orders', const AppDestination.orders()),
        ),
        InsufficientFunds() => (
          'Your balance is too low. Add funds to your wallet, then place the order again.',
          null,
          lead('Add funds', const AppDestination.addFunds()),
        ),
        // Each message goes with the next change of its box.
        BoxesRefused() => (form.refusedBoxes.isEmpty ? null : 'Check the highlighted fields.', null, null),
        OrderFailed(:final failure, :final message) => (message, failureReference(failure), null),
      },
    };
    return Refusal(sentence, reference: reference, action: action, padding: const EdgeInsets.only(bottom: 12));
  }
}

/// The picture of a service for a plate. A logo keeps a wide margin, as in the design of the order pages.
class ServicePicture extends StatelessWidget {
  const ServicePicture(this.art, {required this.width, super.key});

  static const _logoShare = 0.76;

  final ServiceArt art;
  final double width;

  @override
  Widget build(BuildContext context) => art.fills
      ? art.picture(width: width)
      : FractionallySizedBox(
          widthFactor: _logoShare,
          heightFactor: _logoShare,
          child: art.picture(width: width),
        );
}

/// What is ordered: the picture, the name and the category of the service.
class ServiceHead extends StatelessWidget {
  const ServiceHead({required this.name, required this.category, required this.art, super.key});

  ServiceHead.of(Service service, {super.key})
    : name = service.title,
      category = service.category.name,
      art = service.art;

  static const pictureSize = 52.0;

  final String name;
  final String category;
  final ServiceArt art;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Plate(
        size: pictureSize,
        line: true,
        fills: art.fills,
        child: ServicePicture(art, width: pictureSize),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              maxLines: context.largeText ? null : 3,
              overflow: context.largeText ? null : TextOverflow.ellipsis,
              style: AppType.bodyStrong.copyWith(height: 20 / 15),
            ),
            if (category.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(category, style: AppType.small.copyWith(color: context.colors.inkFaint)),
            ],
          ],
        ),
      ),
    ],
  );
}

/// Rows of names and values, at least 48 high, with a line between them.
class OrderRows extends StatelessWidget {
  const OrderRows(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, row) in rows.indexed)
        Container(
          constraints: BoxConstraints(minHeight: index == 0 ? 48 : 49),
          decoration: index == 0
              ? null
              : BoxDecoration(
                  border: Border(top: BorderSide(color: context.colors.line)),
                ),
          child: row,
        ),
    ],
  );
}

/// The shape of the first step while the service is read. What is already known of it stands there at once.
class OrderFormBones extends StatelessWidget {
  const OrderFormBones({required this.known, super.key});

  final Service? known;

  @override
  Widget build(BuildContext context) {
    const row = SizedBox(
      height: 48,
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Bone(width: 92), Bone(width: 52)]),
    );
    return OrderStepFrame(
      button: const AppButton('Continue to payment', after: LucideIcons.arrowRight, onTap: null),
      children: [
        if (known case final known?) ...[
          Surface(padding: const EdgeInsets.all(14), child: ServiceHead.of(known)),
          const SizedBox(height: 12),
        ],
        Breathing(
          label: 'Loading the order form',
          child: Column(
            children: [
              if (known == null) ...[
                const Surface(
                  padding: EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Bone(width: ServiceHead.pictureSize, height: ServiceHead.pictureSize, radius: 15),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Bone(),
                            SizedBox(height: 11),
                            Bone(width: 180),
                            SizedBox(height: 11),
                            Bone(width: 110),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const Surface(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 4),
                    Bone(width: 64),
                    SizedBox(height: 11),
                    Bone(height: 52, radius: 14),
                    SizedBox(height: 11),
                    Bone(width: 210),
                    SizedBox(height: 4),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Surface(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 2), child: OrderRows([row, row])),
            ],
          ),
        ),
      ],
    );
  }
}
