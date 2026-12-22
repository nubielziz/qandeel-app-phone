import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/account/presentation/telegram_head.dart';

const _padding = EdgeInsets.fromLTRB(AppPage.side, 20, AppPage.side, AppPage.side);

/// How a chat is connected, with a word before it and an offer after it while the state needs one.
class TelegramSteps extends StatelessWidget {
  const TelegramSteps({super.key, this.first = 0, this.hasExpired = false, this.after});

  /// The step to begin with: those before it are done.
  final int first;

  /// The last link ran out before it was used.
  final bool hasExpired;
  final Widget? after;

  static const _steps = [
    (LucideIcons.smartphone, 'Press Connect Telegram.'),
    (LucideIcons.send, 'Telegram opens the chat with our bot: press Start.'),
    (LucideIcons.circleCheck, 'Done. The bot answers in that chat, and you can order from it.'),
  ];

  @override
  Widget build(BuildContext context) => Padding(
    padding: _padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasExpired) ...[const _Expired(), const SizedBox(height: 20)],
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 12),
          child: Semantics(header: true, child: const Text('How it works', style: AppType.subheading)),
        ),
        for (final (index, (icon, text)) in _steps.skip(first).indexed) ...[
          if (index > 0) const SizedBox(height: 10),
          _Row(
            child: Row(
              children: [
                AppIcon(icon, size: 23, color: context.colors.accentInk),
                const SizedBox(width: 13),
                Expanded(child: Text(text)),
              ],
            ),
          ),
        ],
        if (after case final after?) ...[const SizedBox(height: 14), after],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Surface(
    radius: 18,
    shadow: [BoxShadow(color: context.colors.line, spreadRadius: 1)],
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: child),
  );
}

class _Expired extends StatelessWidget {
  const _Expired();

  @override
  Widget build(BuildContext context) {
    final (ground, ink) = Tone.warning.of(context.colors);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: AppIcon(LucideIcons.hourglass, size: 18, color: ink),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your link expired. Make a new one to connect.',
                style: AppType.smallStrong.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the connected chat is for, and who else could read it.
class TelegramUse extends StatelessWidget {
  const TelegramUse({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: _padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Card(
          icon: LucideIcons.messageCircle,
          tone: Tone.accent,
          text: TextSpan(
            text: 'Send ',
            children: [
              TextSpan(
                text: '/menu',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: ' in the chat to order and to see your orders and your balance.'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Card(
          icon: LucideIcons.shield,
          text: TextSpan(
            text:
                'Anyone who can open your Telegram account can read your orders there and order from your balance. '
                'Disconnect here if you lose access.',
            style: TextStyle(color: context.colors.inkSoft),
          ),
        ),
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.text, this.tone});

  final LucideIcon icon;
  final Tone? tone;
  final InlineSpan text;

  @override
  Widget build(BuildContext context) => Surface(
    padding: const EdgeInsets.all(16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconTile(icon, tone: tone, size: 42, iconSize: 21, round: false),
        const SizedBox(width: 13),
        Expanded(child: Text.rich(text)),
      ],
    ),
  );
}

/// The page while the connection is read.
class TelegramBones extends StatelessWidget {
  const TelegramBones({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const TelegramHead(
        bridge: TelegramBridge.open,
        words: Column(
          children: [
            SizedBox(height: 5),
            _StageBone(230, 20),
            SizedBox(height: 17),
            _StageBone(290, 12),
            SizedBox(height: 10),
            _StageBone(170, 12),
            SizedBox(height: 5),
          ],
        ),
      ),
      Padding(
        padding: _padding,
        child: Breathing(
          label: 'Reading the connection',
          child: Column(
            children: [
              for (final (index, width) in const [170.0, 240.0, 210.0].indexed) ...[
                if (index > 0) const SizedBox(height: 10),
                _Row(
                  child: Row(
                    children: [
                      const Bone(width: 23, height: 23),
                      const SizedBox(width: 13),
                      Bone(width: width),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  );
}

/// A line that is still to come, on the dark stage.
class _StageBone extends StatelessWidget {
  const _StageBone(this.width, this.height);

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(height / 2)),
  );
}
