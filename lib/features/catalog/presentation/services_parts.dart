import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/common/service_tile.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/catalog/domain/chosen_categories.dart';
import 'package:imei_hub/features/catalog/presentation/categories_sheet.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

/// The way to the search of the shop, with the filters and the camera at its end. It shows the [text] searched for.
class ServicesSearchBox extends StatelessWidget {
  const ServicesSearchBox({
    required this.text,
    required this.filters,
    required this.onSearch,
    required this.onClear,
    required this.onFilter,
    required this.onScan,
    super.key,
  });

  final String text;

  /// How many filters are on.
  final int filters;
  final VoidCallback onSearch;
  final VoidCallback onClear;
  final VoidCallback onFilter;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(16);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.over,
        borderRadius: corners,
        boxShadow: [BoxShadow(color: colors.navigationLine, spreadRadius: 1)],
      ),
      child: Row(
        children: [
          Expanded(
            // Its ground darkens under the finger, inside the corners of the box.
            child: ClipRRect(
              borderRadius: corners,
              child: Pressable(
                onTap: onSearch,
                radius: corners,
                row: true,
                label: text.isEmpty ? _hint : 'Search, $text',
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.fromLTRB(15, 8, 8, 8),
                  child: Row(
                    children: [
                      const AppIcon(LucideIcons.search, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          text.isEmpty ? _hint : text,
                          maxLines: context.largeText ? null : 2,
                          overflow: context.largeText ? null : TextOverflow.ellipsis,
                          style: AppType.body.copyWith(
                            fontWeight: FontWeight.w500,
                            color: text.isEmpty ? colors.inkFaint : colors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (text.isNotEmpty)
            AppIconButton(LucideIcons.x, label: 'Clear the search', size: 19, color: colors.inkFaint, onTap: onClear),
          _FilterButton(filters: filters, onTap: onFilter),
          if (text.isEmpty)
            AppIconButton(
              LucideIcons.scanLine,
              label: 'Scan an IMEI',
              size: 21,
              color: colors.accentInk,
              onTap: onScan,
            ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  static const _hint = 'Search or enter an IMEI';
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.filters, required this.onTap});

  final int filters;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: switch (filters) {
      0 => 'Filter and sort',
      1 => 'Filter and sort, 1 filter on',
      final count => 'Filter and sort, $count filters on',
    },
    radius: BorderRadius.circular(24),
    child: SizedBox.square(
      dimension: 48,
      child: Stack(
        children: [
          Center(child: AppIcon(LucideIcons.slidersHorizontal, size: 20, color: context.colors.accentInk)),
          if (filters > 0)
            Positioned(
              top: 5,
              right: 4,
              child: CountBadge(filters, ground: context.colors.primary, ink: AppColors.onPrimary),
            ),
        ],
      ),
    ),
  );
}

/// What a kind of service is about, under the title of its categories. Null is a list of every kind.
({String title, String note}) _wordsOf(ServiceType? type) => switch (type) {
  ServiceType.imei => (title: 'IMEI categories', note: 'Checks and unlocks'),
  ServiceType.server => (title: 'Server categories', note: 'Activations, credits'),
  ServiceType.remote => (title: 'Remote categories', note: 'Rents by the hour'),
  ServiceType.rent => (title: 'Rent categories', note: 'Tools for rent'),
  ServiceType.file => (title: 'File categories', note: 'Unlock files and firmware'),
  ServiceType.unknown || null => (title: 'All categories', note: 'Every kind'),
};

/// Leads to the categories of the list: the first of them as pictures, and the chosen one by its name.
class CategoryCard extends StatelessWidget {
  const CategoryCard({required this.entries, required this.type, required this.chosen, required this.onTap, super.key});

  /// The categories of the list, staff's choices first; null while they are read.
  final List<CategoryEntry>? entries;
  final ServiceType? type;
  final List<CategoryEntry> chosen;
  final VoidCallback onTap;

  static const _circle = 36.0;
  static const _step = 24.0;

  @override
  Widget build(BuildContext context) {
    final entries = this.entries;
    if (entries == null) return const Breathing(label: 'Loading the categories', child: _CategoryBones());
    final colors = context.colors;
    final large = context.largeText;
    final arts = {for (final entry in chosen.isEmpty ? entries : chosen) artOfCategory(entry.category)}
        .take(3)
        .toList();
    final (:title, :note) = switch (chosen) {
      [] => _wordsOf(type),
      [final one] => (title: one.name, note: serviceCountText(one.category.serviceCount)),
      _ => (title: '${chosen.length} categories', note: chosen.map((entry) => entry.name).join(', ')),
    };
    final change = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Change', style: AppType.smallStrong.copyWith(color: colors.accentInk)),
        const SizedBox(width: 4),
        AppIcon(LucideIcons.chevronDown, size: 16, color: colors.accentInk),
      ],
    );
    return Pressable(
      onTap: onTap,
      radius: BorderRadius.circular(18),
      child: Surface(
        radius: 18,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
          child: Row(
            children: [
              SizedBox(
                width: _circle + _step * (arts.length - 1),
                height: _circle,
                child: Stack(
                  children: [
                    for (final (index, art) in arts.indexed)
                      Positioned(left: index * _step, child: _round(art, colors)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: large ? null : 1,
                      overflow: large ? null : TextOverflow.ellipsis,
                      style: AppType.bodyStrong,
                    ),
                    Text(
                      note,
                      maxLines: large ? null : 1,
                      overflow: large ? null : TextOverflow.ellipsis,
                      style: AppType.small.copyWith(color: colors.inkFaint),
                    ),
                    if (large) change,
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 12), change],
            ],
          ),
        ),
      ),
    );
  }

  static Widget _round(ServiceArt art, AppColors colors) => Container(
    width: _circle,
    height: _circle,
    clipBehavior: Clip.antiAlias,
    padding: EdgeInsets.all(art.fills ? 0 : 6),
    decoration: BoxDecoration(
      color: colors.plate,
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(color: colors.navigationLine, spreadRadius: 3),
        BoxShadow(color: colors.surface, spreadRadius: 2),
      ],
    ),
    child: art.picture(width: _circle),
  );
}

class _CategoryBones extends StatelessWidget {
  const _CategoryBones();

  @override
  Widget build(BuildContext context) => const Surface(
    radius: 18,
    child: SizedBox(
      height: 64,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Bone(width: 72, height: 34, radius: 17),
            SizedBox(width: 12),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 7,
              children: [Bone(width: 118), Bone(width: 82, height: 10)],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Above the services when the text searched for is the number of a phone.
class ImeiNote extends StatelessWidget {
  const ImeiNote({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Surface(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(12, 13, 14, 13),
      child: Row(
        children: [
          const IconTile(LucideIcons.smartphone, tone: Tone.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('This looks like an IMEI', style: AppType.bodyStrong),
                Text('Choose a service for it', style: AppType.small.copyWith(color: context.colors.inkFaint)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// A service whose price may be old, because the shop is out of reach: its cart is grey.
class OldServiceTile extends ServiceTile {
  const OldServiceTile(super.service, {required super.place, super.key, super.imei});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = super.build(context, ref) as ServiceCard;
    return ServiceCard(
      name: card.name,
      price: card.price,
      time: card.time,
      picture: card.picture,
      fills: card.fills,
      heroTag: card.heroTag,
      onTap: card.onTap,
      available: false,
    );
  }
}

/// The place of the services while they are read.
class ServicesBones extends StatelessWidget {
  const ServicesBones({required this.rows, super.key});

  final int rows;

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading the services',
    child: Column(
      spacing: ServiceRow.gap,
      children: [
        for (var i = 0; i < rows; i++)
          ServiceRow([for (var j = 0; j < ServiceRow.columnsOf(context); j++) const ServiceCardBones()]),
      ],
    ),
  );
}
