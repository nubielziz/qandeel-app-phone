import 'package:imei_hub/features/catalog/domain/service.dart';

/// Services that follow each other in one category, drawn under one header.
typedef CategoryGroup = ({ServiceCategory category, List<Service> services});

/// Cuts a list in the group order into its runs. Two runs of one category are never merged: the order is the API's.
List<CategoryGroup> groupByCategory(List<Service> services) {
  final groups = <CategoryGroup>[];
  for (final service in services) {
    if (groups.lastOrNull?.category.id != service.category.id) {
      groups.add((category: service.category, services: []));
    }
    groups.last.services.add(service);
  }
  return groups;
}
