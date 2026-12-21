import 'package:imei_hub/features/catalog/domain/search_text.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:meta/meta.dart';

/// The order of the merchant's price list.
enum PriceListSort { category, name, type }

/// What the merchant's price list shows.
@immutable
final class MerchantPriceQuery {
  factory MerchantPriceQuery({
    String search = '',
    ServiceType? type,
    int? categoryId,
    PriceListSort sort = PriceListSort.category,
  }) {
    final text = cleanText(search);
    return MerchantPriceQuery._(
      search: text.length > 200 ? text.substring(0, 200) : text,
      type: type == ServiceType.unknown ? null : type,
      // The route takes 1 to 16 digits.
      categoryId: categoryId != null && categoryId > 0 && categoryId < 10000000000000000 ? categoryId : null,
      sort: sort,
    );
  }

  const MerchantPriceQuery._({required this.search, required this.type, required this.categoryId, required this.sort});

  final String search;
  final ServiceType? type;
  final int? categoryId;
  final PriceListSort sort;

  (String, ServiceType?, int?, PriceListSort) get _identity => (search, type, categoryId, sort);

  @override
  bool operator ==(Object other) => other is MerchantPriceQuery && other._identity == _identity;

  @override
  int get hashCode => _identity.hashCode;
}
