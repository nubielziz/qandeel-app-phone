import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

/// Says that a visitor's ticket arrived and where its link went: without an order the shop gives that link only by email.
class TicketSent extends ConsumerWidget {
  const TicketSent(this.ticket, {required this.onAnother, super.key});

  static const _ring = 236.0;

  /// How much of the ring's box lies under what is above and below it.
  static const _over = 20.0;
  static const _under = 26.0;

  final SentTicket ticket;

  /// Opens the form again.
  final VoidCallback onAnother;

  Future<void> _openMail(BuildContext context, WidgetRef ref) async {
    final notices = NoticeHost.of(context);
    if (!await ref.read(phoneProvider).openMailApp()) notices.problem('No mail app was found on this phone.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    // A phone with little room gives it to the words.
    final phone = MediaQuery.sizeOf(context);
    final scale = phone.height < 700 ? 0.66 : 1.0;
    final ring = _ring * scale;
    final barEnd = MediaQuery.paddingOf(context).top + 56;
    return AppPage(
      bottom: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppButton('Open your mail app', icon: LucideIcons.mail, onTap: () => unawaited(_openMail(context, ref))),
            const SizedBox(height: 4),
            AppButton('Send another ticket', kind: ButtonKind.text, onTap: onAnother),
          ],
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnnotatedRegion(
              // The status bar has light signs only as long as the stage is under it.
              value: systemBars(context, overDark: true, ground: colors.stage),
              child: Stage(
                radius: Stage.headCorners,
                ringLight: RingLight(
                  centre: Offset(phone.width / 2, barEnd + (_ring / 2 - _over) * scale),
                  radius: 170 * scale,
                  strength: 0.15,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const TopBar('', color: AppColors.onStage),
                    SizedBox(
                      height: (_ring - _over - _under) * scale,
                      child: OverflowBox(
                        maxHeight: ring,
                        alignment: const Alignment(0, 2 * _over / (_over + _under) - 1),
                        child: Center(
                          child: OrderOrbit(
                            size: ring,
                            stage: OrbitStage.paid,
                            from: 0,
                            fills: true,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [colors.outline, colors.surface],
                                ),
                              ),
                              child: Center(
                                child: AppIcon(LucideIcons.mail, size: ring * 0.178, stroke: 1.8, color: colors.ink),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(padding: const EdgeInsets.fromLTRB(28, 0, 28, 28), child: _words(colors)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: AppIcon(LucideIcons.info, size: 17, color: colors.inkFaint),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Check your spam folder if it does not arrive within a few minutes.',
                      style: AppType.small.copyWith(color: colors.inkSoft),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _words(AppColors colors) => Semantics(
    container: true,
    liveRegion: true,
    explicitChildNodes: true,
    child: Column(
      children: [
        Semantics(
          header: true,
          namesRoute: true,
          child: Text('Ticket ${ticket.number} received', textAlign: TextAlign.center, style: AppType.stageTitle),
        ),
        const SizedBox(height: 8),
        Text.rich(
          ticket.email.isEmpty
              ? const TextSpan(text: 'We emailed the link to follow this ticket to the address of your order.')
              : TextSpan(
                  text: 'We emailed a link to ',
                  children: [
                    TextSpan(
                      text: ticket.email,
                      style: const TextStyle(color: AppColors.onStage, fontWeight: FontWeight.w600),
                    ),
                    const TextSpan(text: '. Use it to read our replies and answer.'),
                  ],
                ),
          textAlign: TextAlign.center,
          style: AppType.body.copyWith(color: colors.stageInkSoft),
        ),
      ],
    ),
  );
}
