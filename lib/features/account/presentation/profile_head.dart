import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:intl/intl.dart';

/// Whose profile it is, on the dark stage. The stage reaches up behind the [ProfileBar] that stays above it.
class ProfileHead extends StatelessWidget {
  const ProfileHead(this.account, {super.key});

  final AccountProfile account;

  @override
  Widget build(BuildContext context) {
    final AccountProfile(:name, :email, :rank, :createdAt) = account;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: -ProfileBar.heightOf(context),
          left: 0,
          right: 0,
          bottom: 0,
          child: const Stage(radius: Stage.headCorners, child: SizedBox.expand()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Initials(name, size: 84, ground: context.colors.primary, ink: AppColors.onPrimary),
              ),
              const SizedBox(height: 12),
              Text(
                name.isEmpty ? email : name,
                textAlign: TextAlign.center,
                style: AppType.title.copyWith(color: AppColors.onStage),
              ),
              const SizedBox(height: 9),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [_Chip(rank.name), _Chip('Since ${_month(createdAt)}')],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// "March 2025", in UTC like every other date of the app.
  static String _month(DateTime moment) => DateFormat('MMMM y', 'en_US').format(moment.toUtc());
}

class _Chip extends StatelessWidget {
  const _Chip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 24),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(12)),
    child: Text(label, style: AppType.captionStrong.copyWith(color: AppColors.onStage)),
  );
}

/// The bar over the [ProfileHead]. It stays while the page scrolls and takes the ground of the stage then, so that the
/// signs of the phone's status bar are always over something dark.
class ProfileBar extends StatelessWidget {
  const ProfileBar({required this.scroll, super.key});

  static const _filledAfter = 24.0;

  static double heightOf(BuildContext context) =>
      MediaQuery.paddingOf(context).top + math.max(56, context.lineOf(AppType.heading));

  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final stage = context.colors.stage;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(context, overDark: true, ground: stage),
      child: ListenableBuilder(
        listenable: scroll,
        builder: (context, bar) => ColoredBox(
          color: stage.withValues(alpha: scroll.hasClients ? (scroll.offset / _filledAfter).clamp(0, 1) : 0),
          child: bar,
        ),
        child: const TopBar('Profile', color: AppColors.onStage),
      ),
    );
  }
}
