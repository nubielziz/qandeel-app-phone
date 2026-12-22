import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/navigation/app_stage.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:material_ui/material_ui.dart';

enum LockState {
  open,

  /// The settings of the phone are still being read, so nobody knows yet whether the account may be seen.
  unknown,
  locked,
}

/// Whether the account is behind the fingerprint. It locks at the start of the app and after a while away from it.
final class AppLock extends Notifier<LockState> {
  /// A visit to the payment page, the camera or the mail app is no reason to ask again.
  static const patience = Duration(minutes: 1);

  bool _passed = false;
  DateTime? _awaySince;

  @override
  LockState build() {
    _passed = false;
    _awaySince = null;
    ref
      ..listen(phoneSettingsProvider, (_, _) => _decide())
      ..listen(sessionControllerProvider, (_, _) => _decide())
      ..listen(appActiveProvider, (_, active) {
        final now = ref.read(clockProvider)();
        if (!active) {
          _awaySince = now;
        } else if (_awaySince case final since? when now.difference(since).abs() >= patience) {
          // Also when the clock of the phone was set back meanwhile, which hides how long it was.
          _passed = false;
        }
        _decide();
      });
    return _now();
  }

  void _decide() => state = _now();

  LockState _now() {
    final settings = ref.read(phoneSettingsProvider);
    final session = ref.read(sessionControllerProvider);
    // Whoever signs in from here on has just shown who they are, and a phone without the setting never asks.
    if (session is SignedOut || session is SignInPending || (settings != null && !settings.unlock)) _passed = true;
    if (session is! SignedIn || _passed) return LockState.open;
    return settings == null ? LockState.unknown : LockState.locked;
  }

  /// The owner was confirmed. The question itself can send the app to the back for a while, which is no reason to ask again.
  void unlock() {
    _passed = true;
    _awaySince = null;
    _decide();
  }
}

final appLockProvider = NotifierProvider<AppLock, LockState>(AppLock.new);

/// Whether pages of an account that asks for the fingerprint are open. Android keeps a picture of the last one in its list of recent
/// apps, where nobody would be asked.
final _hidesProvider = Provider<bool>(
  (ref) => ref.watch(sessionControllerProvider) is SignedIn && (ref.watch(phoneSettingsProvider)?.unlock ?? true),
);

/// Covers every page while the app is locked, and asks for the fingerprint by itself. It belongs into the builder of the app, over
/// the navigator and the notices.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  /// Whether the pages have something to go back to, as they told last.
  bool _canGoBack = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(_hidesProvider, fireImmediately: true, (_, hide) {
      unawaited(ref.read(phoneProvider).hideInRecents(hide));
    });
  }

  bool get _covered => ref.read(appLockProvider) != LockState.open;

  /// While the app is locked, "back" is Android's own and leaves the app: it would close a page that nobody sees.
  bool _hold(NavigationNotification note) {
    _canGoBack = note.canHandlePop;
    return _covered;
  }

  void _tellAndroid() {
    if (mounted) NavigationNotification(canHandlePop: _canGoBack && !_covered).dispatch(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appLockProvider, (before, now) {
      if ((before == LockState.open) != (now == LockState.open)) _tellAndroid();
    });
    final lock = ref.watch(appLockProvider);
    final covered = lock != LockState.open;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: covered,
          child: ExcludeSemantics(
            excluding: covered,
            child: TickerMode(
              // Nothing moves or reads on where nobody sees it. The launch ends first, so that the tabs are there once it opens.
              enabled: !covered || ref.watch(appStageProvider) is LaunchStage,
              child: NotificationListener(onNotification: _hold, child: widget.child),
            ),
          ),
        ),
        // It covers at once and leaves softly. On its way out a tap is meant for the page below, not for "Sign out".
        IgnorePointer(
          ignoring: !covered,
          child: AnimatedSwitcher(
            duration: Duration.zero,
            reverseDuration: context.motion(Motion.change),
            // Without a key Flutter takes both for the same child, and the page would not fade.
            child: covered
                ? LockPage(key: const ValueKey('lock'), asks: lock == LockState.locked)
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

/// Leaves the app when "back" is pressed while it is locked. It stands over the app widget, which would close the page below the
/// lock: up to Android 12 the press comes to Flutter whatever [AppLockGate] says.
class AppLockBack extends ConsumerStatefulWidget {
  const AppLockBack({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLockBack> createState() => _AppLockBackState();
}

class _AppLockBackState extends ConsumerState<AppLockBack> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (ref.read(appLockProvider) == LockState.open) return false;
    await SystemNavigator.pop();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The dark page over a locked app.
class LockPage extends ConsumerStatefulWidget {
  const LockPage({required this.asks, super.key});

  /// Whether the fingerprint is asked for as soon as the page is there.
  final bool asks;

  @override
  ConsumerState<LockPage> createState() => _LockPageState();
}

class _LockPageState extends ConsumerState<LockPage> {
  bool _busy = false;
  bool _leaving = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    if (widget.asks) _askSoon();
  }

  @override
  void didUpdateWidget(LockPage old) {
    super.didUpdateWidget(old);
    if (widget.asks && !old.asks) _askSoon();
  }

  void _askSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) unawaited(_ask());
  });

  Future<void> _ask() async {
    // The page can still be on its way out, or the account on its own.
    if (_busy || _leaving || ref.read(appLockProvider) == LockState.open) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final answer = await ref.read(ownerCheckProvider).ask('Unlock IMEI-HUB');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = ownerProblem(answer);
    });
    if (answer == OwnerAnswer.confirmed) ref.read(appLockProvider.notifier).unlock();
  }

  /// The shop is told first, which can take a while.
  Future<void> _signOut() async {
    setState(() => _leaving = true);
    await ref.read(sessionControllerProvider.notifier).signOut();
    if (mounted) setState(() => _leaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final view = MediaQuery.viewPaddingOf(context);
    final edge = EdgeInsets.fromLTRB(28, view.top + 24, 28, view.bottom + 24);
    return AnnotatedRegion(
      value: systemBars(context, overDark: true, ground: colors.stage),
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: 'Locked',
          child: Stage(
            radius: BorderRadius.zero,
            child: !widget.asks
                ? const SizedBox.expand()
                : LayoutBuilder(
                    builder: (context, room) => SingleChildScrollView(
                      padding: edge,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: room.maxHeight - edge.vertical),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 92,
                                height: 92,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.stageQuiet,
                                  borderRadius: BorderRadius.circular(27),
                                ),
                                child: const AppIcon(
                                  LucideIcons.fingerprintPattern,
                                  size: 42,
                                  stroke: 1.8,
                                  color: AppColors.onStage,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            const Text('IMEI-HUB is locked', textAlign: TextAlign.center, style: AppType.stageTitle),
                            const SizedBox(height: 8),
                            Semantics(
                              liveRegion: _problem != null,
                              child: Text(
                                _problem ?? 'Use your fingerprint or screen lock to open it.',
                                textAlign: TextAlign.center,
                                style: AppType.body.copyWith(color: colors.stageInkSoft),
                              ),
                            ),
                            const SizedBox(height: 26),
                            AppButton('Unlock', kind: ButtonKind.stage, busy: _busy, onTap: _ask),
                            const SizedBox(height: 4),
                            AppButton(
                              'Sign out',
                              kind: ButtonKind.text,
                              color: AppColors.onStage,
                              busy: _leaving,
                              onTap: _signOut,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// What to say when the owner of the phone was not confirmed; null when there is nothing to say.
String? ownerProblem(OwnerAnswer answer) => switch (answer) {
  OwnerAnswer.confirmed || OwnerAnswer.dismissed => null,
  OwnerAnswer.unavailable => 'This phone has no screen lock. Set one in its settings first.',
  OwnerAnswer.locked => 'Too many tries. Wait a moment, then try again.',
  OwnerAnswer.failed => 'Your phone could not check that it is you. Try again.',
};

/// Asks for the fingerprint before money is spent, when the person set it so. False when it was not confirmed.
Future<bool> confirmPayment(BuildContext context, WidgetRef ref, {required String amount}) async {
  final settings = ref.read(phoneSettingsProvider);
  if (settings != null && !settings.confirmPayments) return true;
  final notices = NoticeHost.of(context);
  final lock = ref.read(appLockProvider.notifier);
  final answer = await ref.read(ownerCheckProvider).ask('Pay $amount');
  if (ownerProblem(answer) case final problem?) notices.problem(problem);
  if (answer != OwnerAnswer.confirmed) return false;
  // The screen lock of the phone can cover the app for a while. It asked for the same proof.
  lock.unlock();
  return true;
}
