import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/owner_check.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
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
        } else if (_awaySince case final since? when now.difference(since) >= patience) {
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

  void unlock() {
    _passed = true;
    _decide();
  }
}

final appLockProvider = NotifierProvider<AppLock, LockState>(AppLock.new);

/// Covers every page while the app is locked, and asks for the fingerprint by itself.
class AppLockGate extends ConsumerWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(appLockProvider);
    final covered = lock != LockState.open;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: covered,
          child: ExcludeSemantics(excluding: covered, child: child),
        ),
        // It covers at once and leaves softly.
        AnimatedSwitcher(
          duration: Duration.zero,
          reverseDuration: context.motion(Motion.change),
          child: covered ? LockPage(asks: lock == LockState.locked) : const SizedBox.shrink(),
        ),
      ],
    );
  }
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
    if (_busy) return;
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final view = MediaQuery.viewPaddingOf(context);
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
            padding: EdgeInsets.fromLTRB(28, view.top + 24, 28, view.bottom + 24),
            child: !widget.asks
                ? const SizedBox.expand()
                : LayoutBuilder(
                    builder: (context, room) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: room.maxHeight),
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
                            Text(
                              _problem ?? 'Use your fingerprint or your screen lock to open it.',
                              textAlign: TextAlign.center,
                              style: AppType.body.copyWith(color: colors.stageInkSoft),
                            ),
                            const SizedBox(height: 26),
                            AppButton('Unlock', kind: ButtonKind.stage, busy: _busy, onTap: _ask),
                            const SizedBox(height: 4),
                            AppButton(
                              'Sign out',
                              kind: ButtonKind.text,
                              color: AppColors.onStage,
                              onTap: () => ref.read(sessionControllerProvider.notifier).signOut(),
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
};

/// Asks for the fingerprint before money is spent, when the person set it so. False when it was not confirmed.
Future<bool> confirmPayment(BuildContext context, WidgetRef ref, {required String amount}) async {
  final settings = ref.read(phoneSettingsProvider);
  if (settings != null && !settings.confirmPayments) return true;
  final notices = NoticeHost.of(context);
  final answer = await ref.read(ownerCheckProvider).ask('Pay $amount');
  if (ownerProblem(answer) case final problem?) notices.problem(problem);
  return answer == OwnerAnswer.confirmed;
}
