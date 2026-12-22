import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/shop_label.dart';

extension ArtOfService on Service {
  ServiceArt get art => ServiceArt(type: type, picturePath: picturePath, brand: brand, network: network, title: title);
}

/// One service of a list or a row, at the price of whoever looks. A tap opens its page, and its picture flies there.
class ServiceTile extends ConsumerWidget {
  const ServiceTile(
    this.service, {
    required this.place,
    super.key,
    this.imei,
    this.outOfReach = false,
    this.badge,
    this.tall = false,
  });

  final Service service;

  /// The name of the list it stands in: the same service can stand in two rows of one page, and a picture flies from one of them.
  final String place;

  /// The IMEI the person already gave, which goes along to the order form.
  final String? imei;

  /// Whether the shop does not answer: the price may be old, so the cart is grey.
  final bool outOfReach;

  /// See [ServiceCard.badge] and [ServiceCard.tall].
  final String? badge;
  final bool tall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final price = ref.watch(ownPriceProvider(service.id));
    final tag = (place, service.id);
    final art = service.art;
    return ServiceCard(
      name: service.title,
      time: service.delivery.time.isEmpty ? null : service.delivery.time,
      price: switch (price) {
        PublicPrice() => moneyText(ref, service.price.gross),
        OwnPrice(:final price) => moneyText(ref, price),
        PendingPrice() => null,
        UnavailablePrice() => ServiceCard.notAvailable,
        // No price is better than a wrong one.
        FailedPrice() => '—',
      },
      priceName: switch (price) {
        PendingPrice() => 'Loading your price',
        FailedPrice() => 'Your price could not be loaded',
        _ => null,
      },
      obstacle: !price.allowsBuying
          ? ServiceCard.notAvailable
          : outOfReach
          ? 'The shop is out of reach'
          : null,
      badge: badge,
      tall: tall,
      picture: art.picture(framed: (logo) => CardLogo(logo, tall: tall)),
      fills: art.fills,
      heroTag: tag,
      onTap: () => Go.of(context).service(service, imei: imei, heroTag: tag),
    );
  }
}

/// A small coloured word of the shop beside a title, such as "HOT".
class LabelMark extends StatelessWidget {
  const LabelMark(this.label, {super.key});

  final ShopLabel label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 18),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(
      color: Color(0xff000000 | int.parse(label.color.substring(1), radix: 16)),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      label.text,
      style: AppType.tiny.copyWith(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.42,
        color: label.isTextBlack ? const Color(0xff0b0b0c) : const Color(0xffffffff),
      ),
    ),
  );
}
