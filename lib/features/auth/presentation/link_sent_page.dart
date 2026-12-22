import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/orbit/orbit_shape.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/auth/presentation/link_paste.dart';
import 'package:material_ui/material_ui.dart';

/// What the link that is on its way does. The sentences never say whether the address has an account.
enum LinkKind {
  signIn('If that address can sign in, a link is on its way to ', '. $_ends'),
  password('If an account exists for ', ', a link to choose a new password is on its way. $_ends'),
  signUp(
    'If that address can sign in, a link is on its way to ',
    '. $_ends',
    // This app asked for the link, so only here it finishes the account without a question.
    paste: 'Copy it from the email and paste it here to finish at once. Elsewhere you will be asked to confirm your details.',
  );

  const LinkKind(this._before, this._after, {this.paste = 'Copy it from the email and paste it here.'});

  static const _ends = 'It works once and expires in 1 hour.';

  /// The words around the address.
  final String _before;
  final String _after;

  /// Why the link is pasted into the app.
  final String paste;
}

/// Says that a link was emailed, and takes it back in: a mail app opens it on the website.
class LinkSentPage extends ConsumerWidget {
  const LinkSentPage({required this.kind, required this.email, super.key});

  final LinkKind kind;

  /// The address the link was asked for.
  final String email;

  Future<void> _openMail(BuildContext context, WidgetRef ref) async {
    final notices = NoticeHost.of(context);
    if (!await ref.read(phoneProvider).openMailApp()) notices.problem('No mail app was found on this phone.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return AppPage(
      bottom: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppButton('Open your mail app', icon: LucideIcons.mail, onTap: () => unawaited(_openMail(context, ref))),
            const SizedBox(height: 4),
            AppButton('Use a different email', kind: ButtonKind.text, onTap: () => Navigator.maybePop(context)),
          ],
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Head(kind: kind, email: email),
            Padding(
              padding: const EdgeInsets.all(AppPage.side),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Surface(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const IconTile(LucideIcons.link, tone: Tone.accent, size: 42, iconSize: 21, round: false),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('The link opened a browser?', style: AppType.bodyStrong),
                                  Text(kind.paste, style: AppType.small.copyWith(color: colors.inkSoft)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        AppButton(
                          'Paste the link',
                          icon: LucideIcons.clipboardList,
                          kind: ButtonKind.outline,
                          small: true,
                          onTap: () => unawaited(pasteEmailedLink(context, ref)),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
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
                            'Check your spam folder if you do not see it.',
                            style: AppType.small.copyWith(color: colors.inkSoft),
                          ),
                        ),
                      ],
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
}

/// The stage under the status bar: the ring around an envelope, and where the link went.
class _Head extends StatelessWidget {
  const _Head({required this.kind, required this.email});

  static const _ring = 236.0;

  /// How much of the ring's box lies under what is above and below it.
  static const _over = 20.0;
  static const _under = 26.0;

  final LinkKind kind;
  final String email;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // A phone with little room gives it to the words.
    final scale = MediaQuery.sizeOf(context).height < 700 ? 0.66 : 1.0;
    final barEnd = MediaQuery.paddingOf(context).top + 56;
    return AnnotatedRegion(
      // The status bar has light signs only as long as the stage is under it.
      value: systemBars(context, overDark: true, ground: colors.stage),
      child: LayoutBuilder(
        builder: (context, room) => Stage(
          radius: Stage.headCorners,
          ringLight: RingLight(
            centre: Offset(room.maxWidth / 2, barEnd + (_ring / 2 - _over) * scale),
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
                  maxHeight: _ring * scale,
                  alignment: const Alignment(0, 2 * _over / (_over + _under) - 1),
                  child: _MailRing(scale: scale),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                child: Column(
                  children: [
                    Semantics(
                      header: true,
                      namesRoute: true,
                      child: const Text('Check your email', textAlign: TextAlign.center, style: AppType.stageTitle),
                    ),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        text: kind._before,
                        children: [
                          TextSpan(
                            text: email,
                            style: const TextStyle(color: AppColors.onStage, fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: kind._after),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: AppType.body.copyWith(color: colors.stageInkSoft),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ring as far as something that was sent, around an envelope. It draws itself once the page has arrived.
class _MailRing extends StatefulWidget {
  const _MailRing({required this.scale});

  final double scale;

  @override
  State<_MailRing> createState() => _MailRingState();
}

class _MailRingState extends State<_MailRing> with SingleTickerProviderStateMixin {
  late final AnimationController _travel = AnimationController(vsync: this, duration: Motion.ring);
  late final Animation<OrbitValue> _value = _travel.drive(
    Animatable.fromCallback((t) => OrbitValue(OrbitStage.paid.travelled * Motion.ringCurve.transform(t))),
  );
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      _route?.animation?.removeStatusListener(_draw);
      _route = route?..animation?.addStatusListener(_draw);
    }
    context.stillMotion ? _travel.value = 1 : _draw(route?.animation?.status ?? AnimationStatus.completed);
  }

  void _draw(AnimationStatus arrival) {
    // A page is built once out of sight first, and counts as arrived then.
    if (arrival.isCompleted && !(_route?.offstage ?? false) && _travel.isDismissed) _travel.forward();
  }

  @override
  void dispose() {
    _route?.animation?.removeStatusListener(_draw);
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final size = _Head._ring * widget.scale;
    final corners = BorderRadius.circular(27 * widget.scale);
    // How dark the theme is, while one fades into the other: a dark plate shines at its edges.
    final night = colors.stageEdge.a / AppColors.dark.stageEdge.a;
    return ExcludeSemantics(
      child: Orbit(
        size: Size.square(size),
        shape: OrbitShape.box(size, ball: 0.856),
        value: _value,
        child: Container(
          width: 92 * widget.scale,
          height: 92 * widget.scale,
          decoration: BoxDecoration(
            borderRadius: corners,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [colors.outline, colors.surface],
            ),
            boxShadow: [BoxShadow(color: AppColors.onStage.withValues(alpha: 0.07 * night), spreadRadius: 1)],
          ),
          child: CustomPaint(
            foregroundPainter: TopLight(corners, AppColors.onStage.withValues(alpha: 0.16 * night)),
            child: Center(
              child: AppIcon(LucideIcons.mail, size: 42 * widget.scale, stroke: 1.8, color: colors.ink),
            ),
          ),
        ),
      ),
    );
  }
}
