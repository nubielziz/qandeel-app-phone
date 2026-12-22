import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/rolling_text.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/checkout/domain/checkout_access.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// Why a service cannot be ordered here, and what to do instead.
enum _Closed {
  /// This merchant account may not buy it.
  account('This service is not available for your account.', 'Contact support', AppDestination.support()),

  /// Its order form cannot be read ([isRefusedAddress]).
  address(
    'This service cannot be ordered in the app yet. Our team will help you with it.',
    'Contact support',
    AppDestination.support(),
  ),

  /// The checkout sells no file services.
  file(
    'This service cannot be bought online yet. File services are handled by our team.',
    'Contact support',
    AppDestination.support(),
  ),
  signIn('Sign in to order this service.', 'Sign in', AppDestination.signIn());

  const _Closed(this.reason, this.action, this.destination);

  final String reason;
  final String action;
  final AppDestination destination;
}

/// The bar with the price and "Order now". Where the service cannot be ordered it says why, and the button leads to what helps.
class ServiceBar extends ConsumerWidget {
  const ServiceBar(this.service, {required this.perUnit, super.key, this.readable = true, this.imei, this.quantity});

  final Service service;

  /// Whether an order can hold more than one, so that the price is only that of one unit.
  final bool perUnit;

  /// Whether the page of the service can be read, which the checkout starts with. A merchant's order form does without it.
  final bool readable;
  final String? imei;
  final int? quantity;

  _Closed? _closed(WidgetRef ref, OwnPriceState price) {
    if (!price.allowsBuying) return _Closed.account;
    final guests =
        ref.watch(environmentProvider).guestCheckout &&
        // Until the shop's settings are read the checkout itself decides.
        (ref.watch(shopConfigProvider).value?.guestCheckout ?? true);
    return switch (checkoutAccess(ref.watch(sessionControllerProvider), guestCheckout: guests)) {
      AccessMerchant() || AccessUndecided() => null,
      _ when service.type == ServiceType.file => _Closed.file,
      _ when !readable => _Closed.address,
      AccessNeedsSignIn() => _Closed.signIn,
      AccessGuest() || AccessAccount() => null,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final price = ref.watch(ownPriceProvider(service.id));
    final closed = _closed(ref, price);
    final button = closed == null
        ? AppButton(
            'Order now',
            icon: LucideIcons.shoppingCart,
            onTap: () => Go.of(context).order(service, imei: imei, quantity: quantity),
          )
        : AppButton(
            closed.action,
            kind: closed == _Closed.signIn ? ButtonKind.primary : ButtonKind.outline,
            onTap: () => Go.of(context).to(closed.destination),
          );
    final merchant = ref.watch(accountProvider)?.family.isMerchant ?? false;
    return BottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (closed != null) ...[_Reason(closed.reason), const SizedBox(height: 12)],
          _Sides(
            price: price is UnavailablePrice
                ? null
                : _Price(
                    price,
                    unit: service.price.net,
                    label: '${merchant ? 'Your price' : 'Price'}${perUnit ? ' per unit' : ''}',
                  ),
            button: button,
          ),
        ],
      ),
    );
  }
}

class _Reason extends StatelessWidget {
  const _Reason(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: (context.lineOf(AppType.small) - 16) / 2),
            child: AppIcon(LucideIcons.info, size: 16, color: colors.inkFaint),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: AppType.small.copyWith(color: colors.inkSoft)),
          ),
        ],
      ),
    );
  }
}

/// The price beside the button, or over it when the text is large.
class _Sides extends StatelessWidget {
  const _Sides({required this.price, required this.button});

  final Widget? price;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final price = this.price;
    if (price == null) return button;
    if (context.largeText) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [price, button]);
    }
    return LayoutBuilder(
      builder: (context, room) => Row(
        spacing: 16,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room.maxWidth * 0.46),
            child: price,
          ),
          Expanded(child: button),
        ],
      ),
    );
  }
}

class _Price extends ConsumerWidget {
  const _Price(this.price, {required this.unit, required this.label});

  final OwnPriceState price;

  /// The public price. Without tax, as in the lists: the tax stands in a line of its own.
  final Money unit;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amount = switch (price) {
      PublicPrice() => moneyText(ref, unit),
      OwnPrice(:final price) => moneyText(ref, price),
      PendingPrice() || UnavailablePrice() || FailedPrice() => null,
    };
    final large = context.largeText;
    final name = Text(label, style: AppType.caption.copyWith(color: context.colors.inkFaint));
    final value = SizedBox(
      height: context.lineOf(AppType.priceLarge),
      child: switch (amount) {
        final amount? => RollingText(amount, style: AppType.priceLarge),
        null when price is PendingPrice => Semantics(
          label: 'Loading your price',
          child: const Align(alignment: Alignment.centerLeft, widthFactor: 1, child: Bone(width: 76, height: 22)),
        ),
        // No price is better than a wrong one: the order form reads it again.
        null => Text('—', semanticsLabel: 'Your price could not be loaded', style: AppType.priceLarge),
      },
    );
    return MergeSemantics(
      child: large
          ? LayoutBuilder(
              builder: (context, room) => Row(
                children: [
                  Expanded(child: name),
                  const SizedBox(width: 12),
                  // A long amount gets smaller before it takes the room of its name.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: room.maxWidth * 0.62),
                    child: value,
                  ),
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [name, value],
            ),
    );
  }
}

/// The bar while the service is still being read.
class ServiceBarBones extends StatelessWidget {
  const ServiceBarBones({super.key});

  @override
  Widget build(BuildContext context) => BottomBar(
    child: ExcludeSemantics(
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Bone(width: 48, height: 10), SizedBox(height: 9), Bone(width: 76, height: 22)],
            ),
            const SizedBox(width: 16),
            const Expanded(child: Bone(height: 52, radius: 16)),
          ],
        ),
      ),
    ),
  );
}
