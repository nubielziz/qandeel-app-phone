import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The page of an emailed link while nothing is typed: what its button does, and what came of it.
///
/// The ring is on its way while the button waits, closes when the link did its work, and turns grey when the link is spent.
class LinkOutcome extends StatelessWidget {
  const LinkOutcome({
    required this.stage,
    required this.icon,
    required this.title,
    required this.text,
    required this.actions,
    super.key,
    this.refusal,
    this.body,
  });

  /// [OrbitStage.paid] while the button waits, then [OrbitStage.completed] or [OrbitStage.rejected].
  final OrbitStage stage;
  final LucideIcon icon;
  final String title;
  final InlineSpan text;

  /// The buttons in the lower bar, the main one first.
  final List<Widget> actions;

  /// Why the last try was refused, over the buttons.
  final Widget? refusal;

  /// The part under the dark stage.
  final Widget? body;

  static const _ring = 236.0;

  /// The empty edges of the ring's box reach under the bar and under the title.
  static const _ringOver = 20 / _ring;
  static const _ringUnder = 26 / _ring;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // A phone with little room and large text gives its place to the words.
    final ring = MediaQuery.sizeOf(context).height < 700 ? _ring * 0.66 : _ring;
    return AppPage(
      bottom: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?refusal,
            for (final (index, action) in actions.indexed) ...[if (index > 0) const SizedBox(height: 4), action],
          ],
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnnotatedRegion<SystemUiOverlayStyle>(
              value: systemBars(context, overDark: true, ground: colors.over),
              child: LayoutBuilder(
                builder: (context, room) => Between(
                  // A grey ring throws no gold light.
                  on: stage == OrbitStage.rejected,
                  builder: (context, spent, content) => Stage(
                    radius: Stage.headCorners,
                    padding: const EdgeInsets.only(bottom: 28),
                    ringLight: RingLight(
                      centre: Offset(
                        room.maxWidth / 2,
                        MediaQuery.paddingOf(context).top + 56 + ring * (0.5 - _ringOver),
                      ),
                      radius: ring * 170 / _ring,
                      strength: 0.15 * (1 - spent),
                    ),
                    child: content!,
                  ),
                  child: Column(
                    children: [
                      const TopBar('', color: AppColors.onStage),
                      SizedBox(
                        height: ring * (1 - _ringOver - _ringUnder),
                        child: OverflowBox(
                          alignment: const Alignment(0, 2 * _ringOver / (_ringOver + _ringUnder) - 1),
                          minHeight: 0,
                          maxHeight: ring,
                          child: OrderOrbit(
                            size: ring,
                            stage: stage,
                            // A result that opens by itself draws its ring; one that follows the button goes on from there.
                            from: stage.isOver ? 0 : null,
                            fills: true,
                            mark: true,
                            child: _Tile(icon, size: ring * 42 / _ring),
                          ),
                        ),
                      ),
                      _Changing(
                        title,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            children: [
                              Semantics(
                                container: true,
                                header: true,
                                namesRoute: true,
                                liveRegion: stage.isOver,
                                child: Text(title, textAlign: TextAlign.center, style: AppType.stageTitle),
                              ),
                              const SizedBox(height: 8),
                              Text.rich(
                                text,
                                textAlign: TextAlign.center,
                                style: AppType.body.copyWith(color: colors.stageInkSoft),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _Changing(
              title,
              child: Padding(padding: const EdgeInsets.fromLTRB(AppPage.side, 16, AppPage.side, 24), child: body),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fades new content in when [of] is another one. The old one leaves at once, so that two texts never lie over each other.
class _Changing extends StatelessWidget {
  const _Changing(this.of, {required this.child});

  final Object of;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: context.motion(Motion.enter),
    switchInCurve: Motion.enterCurve,
    layoutBuilder: (current, _) => current!,
    child: KeyedSubtree(key: ValueKey(of), child: child),
  );
}

/// The icon in the middle of the ring. Its ground is light on the light theme's stage and a dark glass on the dark one.
class _Tile extends StatelessWidget {
  const _Tile(this.icon, {required this.size});

  final LucideIcon icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.pictureMid, colors.surface],
        ),
      ),
      child: Center(
        child: AppIcon(icon, size: size, stroke: 1.8, color: colors.ink),
      ),
    );
  }
}

/// What a sign-in link did beside signing in: the account it opened, and the orders that a guest had placed.
class LinkNews extends StatelessWidget {
  const LinkNews(this.link, {super.key, this.signOut});

  final LinkExchange link;

  /// The button under the name of the account. Without it the page names the account itself.
  final Widget? signOut;

  @override
  Widget build(BuildContext context) {
    final orders = link.claimedOrders;
    return RowGroup(
      children: [
        if ((link.openedFor, signOut) case (final email?, final signOut?))
          _News(
            LucideIcons.userRound,
            tone: Tone.accent,
            text: TextSpan(
              text: 'You are signed in as ',
              children: [
                TextSpan(text: email, style: AppType.bodyStrong),
                const TextSpan(text: '.'),
              ],
            ),
            action: signOut,
          ),
        if (orders > 0)
          _News(
            LucideIcons.packageOpen,
            tone: Tone.success,
            text: TextSpan(
              text: orders == 1
                  ? '1 guest order was added to your account.'
                  : '${formatNumber(orders)} guest orders were added to your account.',
            ),
          ),
        if (link.claimBusy)
          const _News(
            LucideIcons.clock,
            tone: Tone.warning,
            text: TextSpan(
              text: 'Your guest orders could not be added just now. Ask for a new sign-in link later to try again.',
            ),
          ),
      ],
    );
  }
}

class _News extends StatelessWidget {
  const _News(this.icon, {required this.tone, required this.text, this.action});

  final LucideIcon icon;
  final Tone tone;
  final InlineSpan text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconTile(icon, tone: tone, size: 42, iconSize: 21, round: false),
            const SizedBox(width: 12),
            Expanded(child: Text.rich(text, style: AppType.body)),
          ],
        ),
        if (action case final action?) ...[const SizedBox(height: 14), action],
      ],
    ),
  );
}

extension NewsOfLink on LinkExchange {
  /// Whether something has to be read before the person goes on.
  bool get hasOrderNews => claimedOrders > 0 || claimBusy;
  bool get hasNews => hasOrderNews || openedFor != null;
}

extension SpentLink on Failure {
  /// The link was used before, or it is too old. Only a new one helps.
  bool get isSpentLink => switch (this) {
    ApiFailure(status: 410) => true,
    _ => false,
  };
}

extension LinkPageOfContext on BuildContext {
  /// Whether the page is still open. It lives on for a moment while it leaves.
  bool get isOpenPage => mounted && (ModalRoute.of(this)?.isActive ?? false);

  /// Closes the page, also from under another one: a sign-in that asks for a code opens that page over it.
  void leavePage() {
    if (!isOpenPage) return;
    final route = ModalRoute.of(this)!;
    route.isCurrent ? Navigator.pop(this) : Navigator.removeRoute(this, route);
  }

  /// Says that the link did its work, but the account could not be read. The link is used up, so only the reading is tried again.
  void tellUnread(SessionController session) {
    if (!isOpenPage) return;
    NoticeHost.of(this).problem(
      'You are signed in, but your account could not be loaded.',
      action: (label: 'Try again', onTap: () => unawaited(session.restore())),
    );
  }

  /// Goes to the sign-in in place of this page. Under another page it only leaves: that one is what the person sees.
  void replaceBySignIn() {
    if (!isOpenPage) return;
    if (!ModalRoute.of(this)!.isCurrent) return leavePage();
    Go.of(this).to(const AppDestination.signIn(), replace: true);
  }
}

/// "Sign out" on the page of a sign-in link: the account on this phone is not the one the person wants.
mixin SignsOut<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool signingOut = false;

  Future<void> signOut() async {
    if (signingOut) return;
    setState(() => signingOut = true);
    try {
      await ref.read(sessionControllerProvider.notifier).signOut();
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }
}
