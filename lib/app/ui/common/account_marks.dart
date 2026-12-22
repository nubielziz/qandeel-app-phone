import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The bell of the account's notifications. A visitor has none.
class AccountBell extends ConsumerWidget {
  const AccountBell({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(accountScopeOrNullProvider) == null) return const SizedBox.shrink();
    return BellButton(
      unread: ref.watch(unreadCountProvider) ?? 0,
      color: color,
      onTap: () => Go.of(context).to(const AppDestination.notifications()),
    );
  }
}

/// "Zain Mobile Hub" as "ZH": the first letters of the first and the last word.
String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();
  if (words.isEmpty) return '';
  String first(String word) => word.characters.first.toUpperCase();
  return words.length == 1 ? first(words.single) : first(words.first) + first(words.last);
}

/// The initials of the account in a circle.
class Initials extends StatelessWidget {
  const Initials(this.name, {required this.size, required this.ground, required this.ink, super.key});

  final String name;
  final double size;
  final Color ground;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final initials = initialsOf(name);
    // In a bar the letters take more of the circle and are lighter than on the head of a page.
    final letters = size < 48
        ? AppType.smallStrong.copyWith(fontSize: (size * 0.38).roundToDouble(), fontWeight: FontWeight.w700)
        : AppType.title.copyWith(fontSize: (size * 0.348).roundToDouble(), letterSpacing: size * -0.0035);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: ground, shape: BoxShape.circle),
        child: initials.isEmpty
            ? AppIcon(LucideIcons.userRound, size: size * 0.5, color: ink)
            : Text(
                initials,
                textScaler: TextScaler.noScaling,
                style: letters.copyWith(color: ink),
              ),
      ),
    );
  }
}

/// The circle that leads to the account page: the initials of the account, or a person for a visitor.
class AccountButton extends ConsumerWidget {
  const AccountButton({required this.ground, required this.ink, super.key});

  final Color ground;
  final Color ink;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Pressable(
    onTap: () => Go.of(context).to(const AppDestination.account()),
    label: 'Account',
    radius: BorderRadius.circular(24),
    child: SizedBox.square(
      dimension: 48,
      child: Center(
        child: Initials(
          ref.watch(accountProvider.select((account) => account?.name ?? '')),
          size: 34,
          ground: ground,
          ink: ink,
        ),
      ),
    ),
  );
}
