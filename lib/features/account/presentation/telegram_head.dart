import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// How far the shop and the chat are from each other in the picture.
enum TelegramBridge { open, waiting, joined }

/// The head of the Telegram page: the shop, the chat and what is between them, then how the connection stands.
class TelegramHead extends StatelessWidget {
  const TelegramHead({required this.bridge, super.key, this.words});

  static const title = 'Telegram';

  final TelegramBridge bridge;

  /// Null while the connection is read. Another key fades them over.
  final TelegramWords? words;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: systemBars(context, overDark: true, ground: context.colors.page),
    child: Stage(
      radius: Stage.headCorners,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TopBar(title, color: AppColors.onStage),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 22, 0, 26),
            child: ExcludeSemantics(child: _Picture(bridge)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
            child: LoadingSwap(
              ready: words != null,
              waiting: const _WordBones(),
              child: words == null ? const SizedBox.shrink() : FadesOver(child: words!),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The title and the text of one state.
class TelegramWords extends StatelessWidget {
  const TelegramWords(this.title, {super.key, this.text});

  final String title;
  final InlineSpan? text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // The state can change while the person is in the other app or by itself.
      Semantics(
        header: true,
        liveRegion: true,
        child: Text(title, textAlign: TextAlign.center, style: AppType.title),
      ),
      if (text case final text?) ...[
        const SizedBox(height: 8),
        Text.rich(
          text,
          textAlign: TextAlign.center,
          style: AppType.body.copyWith(color: context.colors.stageInkSoft),
        ),
      ],
    ],
  );
}

/// The shape of the words: one line for the title, two for the text.
class _WordBones extends StatelessWidget {
  const _WordBones();

  static Widget _line(double width, double height) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(color: AppColors.stageQuiet, borderRadius: BorderRadius.circular(height / 2)),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 5),
      _line(230, 20),
      const SizedBox(height: 17),
      _line(290, 12),
      const SizedBox(height: 10),
      _line(170, 12),
      const SizedBox(height: 5),
    ],
  );
}

/// Fades one content into the next, while the room takes the height of the new one.
class FadesOver extends StatelessWidget {
  const FadesOver({required this.child, super.key});

  /// Another key is another content.
  final Widget child;

  /// What leaves takes no room and is no longer read out.
  static Widget _onlyNew(Widget? current, List<Widget> previous) => Stack(
    children: [
      for (final old in previous)
        Positioned(
          key: old.key,
          left: 0,
          right: 0,
          top: 0,
          child: IgnorePointer(child: ExcludeSemantics(child: old)),
        ),
      ?current,
    ],
  );

  @override
  Widget build(BuildContext context) => context.stillMotion
      ? child
      : AnimatedSize(
          duration: Motion.change,
          curve: Motion.enterCurve,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: Motion.enter,
            reverseDuration: Motion.exit,
            layoutBuilder: _onlyNew,
            child: child,
          ),
        );
}

class _Picture extends StatelessWidget {
  const _Picture(this.bridge);

  static const _tile = 84.0;

  /// The mark in the middle of the way.
  static const _mark = 30.0;

  final TelegramBridge bridge;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(25);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        CustomPaint(
          foregroundPainter: TopLight(corners, colors.sheen),
          child: Container(
            width: _tile,
            height: _tile,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [colors.pictureMid, colors.pictureEdge],
              ),
              borderRadius: corners,
              boxShadow: [BoxShadow(color: colors.sheen, spreadRadius: 1)],
            ),
            child: Image.asset('assets/images/logo-mark${dark ? '-inverse' : ''}.webp', width: 62),
          ),
        ),
        SizedBox(width: 58, height: _mark, child: _Between(bridge)),
        Container(
          width: _tile,
          height: _tile,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: colors.primary, borderRadius: corners),
          child: const AppIcon(LucideIcons.send, size: 38, stroke: 1.9),
        ),
      ],
    );
  }
}

/// Dots while nothing is connected, the ring over them while the app waits for the person, a line with a check when it is done.
class _Between extends StatelessWidget {
  const _Between(this.bridge);

  final TelegramBridge bridge;

  @override
  Widget build(BuildContext context) {
    final waits = bridge == TelegramBridge.waiting;
    return Between(
      on: bridge == TelegramBridge.joined,
      duration: Motion.enter,
      builder: (context, joined, ring) => CustomPaint(
        painter: _BridgePainter(context.colors.primary, joined, hasGap: waits),
        child: Center(
          child: waits ? ring : Transform.scale(scale: joined, child: const _Joined()),
        ),
      ),
      child: const OrbitSpinner(size: _Picture._mark),
    );
  }
}

class _Joined extends StatelessWidget {
  const _Joined();

  @override
  Widget build(BuildContext context) => Container(
    width: _Picture._mark,
    height: _Picture._mark,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: AppColors.markDone, shape: BoxShape.circle),
    child: const AppIcon(LucideIcons.check, size: 17, stroke: 3),
  );
}

class _BridgePainter extends CustomPainter {
  const _BridgePainter(this.line, this.joined, {required this.hasGap});

  static const _thick = 3.0;

  final Color line;

  /// How much of the way the line has gone, from 0 to 1.
  final double joined;

  /// Whether the dots leave room for the ring in the middle.
  final bool hasGap;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final reached = size.width * joined;
    final dot = Paint()..color = AppColors.onStage.withValues(alpha: 0.45);
    final gap = hasGap ? size.height / 2 + _thick : 0;
    for (var x = 2 * _thick / 3; x < size.width; x += 2 * _thick) {
      if (x > reached && (x - size.width / 2).abs() >= gap) canvas.drawCircle(Offset(x, middle), _thick / 2, dot);
    }
    canvas.drawRect(Rect.fromLTWH(0, middle - _thick / 2, reached, _thick), Paint()..color = line);
  }

  @override
  bool shouldRepaint(_BridgePainter old) => old.line != line || old.joined != joined || old.hasGap != hasGap;
}
