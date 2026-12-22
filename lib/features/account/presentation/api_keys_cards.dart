import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/account/presentation/profile_parts.dart';

/// A key that was not revoked, with everything the account may know about it.
class ApiKeyCard extends StatelessWidget {
  const ApiKeyCard(this.apiKey, {required this.state, super.key});

  final ApiKey apiKey;
  final ApiKeyState state;

  @override
  Widget build(BuildContext context) {
    final ApiKey(:name, :prefix, :allowedIps, :rateLimitPerMin, :lastUsedAt, :lastUsedIp, :expiresAt, :createdAt) =
        apiKey;
    final large = context.largeText;
    final badge = state == ApiKeyState.expired
        ? const StateBadge('Expired', tone: Tone.warning, icon: LucideIcons.clock)
        : const StateBadge('Active', tone: Tone.success, icon: LucideIcons.check);
    return DetailsCard(
      head: MergeSemantics(
        child: Row(
          children: [
            const IconTile(LucideIcons.keyRound, tone: Tone.accent, size: 42, iconSize: 21, round: false),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Heading(Text(name, style: AppType.subheading)),
                  _Prefix(prefix),
                  // Beside a large text it would leave no room for the name.
                  if (large) badge,
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: 12), badge],
          ],
        ),
      ),
      rows: [
        ValueRow('Allowed IPs', allowedIps.isEmpty ? 'Any address' : allowedIps.map(_breakable).join('\n')),
        ValueRow('Rate limit', '${formatNumber(rateLimitPerMin)} requests per minute'),
        ValueRow('Last used', lastUsedAt == null ? 'Never used' : formatDateTime(lastUsedAt)),
        if (lastUsedIp.isNotEmpty) ValueRow('Last used from', _breakable(lastUsedIp)),
        ValueRow('Expires', expiresAt == null ? 'No expiry' : formatDate(expiresAt)),
        ValueRow('Created', formatDate(createdAt)),
      ],
    );
  }

  /// A long IPv6 address goes on in the next line after a colon, not in the middle of a group.
  static String _breakable(String address) => address.replaceAll(':', ':\u200b');
}

/// The start of a key, by which the person knows it again.
class _Prefix extends StatelessWidget {
  const _Prefix(this.prefix);

  final String prefix;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
    decoration: BoxDecoration(color: context.colors.sunken, borderRadius: BorderRadius.circular(7)),
    child: Text('$prefix…', style: AppType.small.tabular.copyWith(color: context.colors.inkSoft)),
  );
}

/// A key that was revoked is only history: its name and when it was used last.
class RevokedKeyRow extends StatelessWidget {
  const RevokedKeyRow(this.apiKey, {super.key});

  final ApiKey apiKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final large = context.largeText;
    final badge = Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          AppIcon(LucideIcons.ban, size: 13, stroke: 2.4, color: colors.inkSoft),
          Text('Revoked', style: AppType.captionStrong.copyWith(color: colors.inkSoft)),
        ],
      ),
    );
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: colors.sunken, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  Text(apiKey.name, style: AppType.bodyStrong.copyWith(color: colors.inkSoft)),
                  Text(switch (apiKey.lastUsedAt) {
                    final used? => 'Last used ${formatDate(used)}',
                    null => 'Never used',
                  }, style: AppType.small.copyWith(color: colors.inkSoft)),
                  if (large) badge,
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: 12), badge],
          ],
        ),
      ),
    );
  }
}

/// The shape of an [ApiKeyCard] while the keys are read.
class ApiKeyBones extends StatelessWidget {
  const ApiKeyBones({super.key});

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Your API keys are loading',
    child: DetailsCard(
      head: const Row(
        children: [
          Bone(width: 42, height: 42, radius: 13),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Bone(width: 104, height: 13), SizedBox(height: 11), Bone(width: 84, height: 20, radius: 7)],
            ),
          ),
          Bone(width: 72, height: 24, radius: 12),
        ],
      ),
      rows: [
        for (final (name, value) in const [(78.0, 96.0), (66.0, 164.0), (62.0, 172.0), (52.0, 70.0), (54.0, 88.0)])
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Bone(width: name),
              Bone(width: value),
            ],
          ),
      ],
    ),
  );
}
