import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The frame of a step that a sign-in still asks for. Back, by the arrow or by the phone, gives the sign-in up: the
/// session ends, and the app closes the page with it.
class SignInStepFrame extends ConsumerStatefulWidget {
  const SignInStepFrame({required this.child, super.key, this.bottom});

  final Widget child;
  final Widget? bottom;

  @override
  ConsumerState<SignInStepFrame> createState() => _SignInStepFrameState();
}

class _SignInStepFrameState extends ConsumerState<SignInStepFrame> {
  bool _leaving = false;

  void _leave() {
    if (_leaving) return;
    setState(() => _leaving = true);
    unawaited(ref.read(sessionControllerProvider.notifier).signOut());
  }

  Widget? _resting(Widget? part) => part == null ? null : IgnorePointer(ignoring: _leaving, child: part);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: AppPage(
      bar: TopBar('', onBack: _leave, actions: [if (_leaving) const _Leaving()]),
      bottom: _resting(widget.bottom),
      child: _resting(widget.child)!,
    ),
  );
}

/// Without a connection the sign-out takes a while.
class _Leaving extends StatelessWidget {
  const _Leaving();

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: 'Going back to the sign-in',
    child: RiseIn(
      rises: false,
      child: SizedBox.square(
        dimension: 48,
        child: Center(child: OrbitSpinner(color: context.colors.inkFaint)),
      ),
    ),
  );
}
