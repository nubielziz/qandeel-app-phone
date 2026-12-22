import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/antibot/turnstile_providers.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// The anti-bot check as the card shows it. A test has no web view and puts its own here.
abstract interface class SecurityWidget {
  ValueListenable<TurnstileState> get state;
  void prepare();
  Widget get view;
}

final class _TurnstileWidget implements SecurityWidget {
  const _TurnstileWidget(this._check);

  final TurnstileCheck _check;

  @override
  ValueListenable<TurnstileState> get state => _check.state;

  @override
  void prepare() => _check.prepare();

  @override
  Widget get view => WebViewWidget(key: ObjectKey(_check.controller), controller: _check.controller);
}

final securityWidgetProvider = Provider<SecurityWidget>((ref) => _TurnstileWidget(ref.watch(turnstileCheckProvider)));

/// The anti-bot check of a protected form. It works by itself; only when it needs a tap does the card open and show it.
class SecurityCheckCard extends ConsumerStatefulWidget {
  const SecurityCheckCard({super.key});

  @override
  ConsumerState<SecurityCheckCard> createState() => _SecurityCheckCardState();
}

class _SecurityCheckCardState extends ConsumerState<SecurityCheckCard> {
  /// The widget of the check asks for at least 65.
  static const _boxHeight = 70.0;

  /// The least it asks for across, which a narrow phone does not have.
  static const _boxWidth = 300.0;

  late final SecurityWidget _check = ref.read(securityWidgetProvider);

  /// Android can show one web view in one place only. A form that is covered by another one lets go of it, and the new form takes
  /// it a moment later.
  bool _holds = false;
  Timer? _take;

  /// Brings the box into view once the card is open.
  Timer? _reveal;

  /// The way of the page in and out.
  Animation<double>? _transition;

  @override
  void initState() {
    super.initState();
    _check.state.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route?.animation != _transition) {
      _transition?.removeStatusListener(_leave);
      _transition = route?.animation?..addStatusListener(_leave);
    }
    if (route != null && !route.isCurrent) {
      _letGo();
    } else if (!_holds) {
      _take ??= Timer(Motion.enter, () {
        setState(() => _holds = true);
        _check.prepare();
      });
    }
  }

  void _letGo() {
    _take?.cancel();
    _take = null;
    _holds = false;
  }

  /// A page that is closed is not told that it is no longer the current one, and its way out can take longer than the form under
  /// it waits.
  void _leave(AnimationStatus status) {
    if (status == AnimationStatus.reverse) setState(_letGo);
  }

  void _changed() {
    _reveal?.cancel();
    switch (_check.state.value) {
      case TurnstileState.idle when _holds:
        _check.prepare();
      case TurnstileState.needsPerson:
        _reveal = Timer(Motion.change, _show);
      default:
    }
  }

  /// The button of a long form can stand below while the card is out of sight: the form would wait for a tap nobody knows of. A
  /// person who is typing is not moved away from the field.
  void _show() {
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (!_holds || typing) return;
    final card = context.findRenderObject()! as RenderBox;
    card.showOnScreen(
      // Off the edge, and with the last step of its opening, which this can be ahead of.
      rect: (Offset.zero & card.size).inflate(14),
      duration: context.motion(Motion.change),
      curve: Motion.enterCurve,
    );
  }

  @override
  void dispose() {
    _take?.cancel();
    _reveal?.cancel();
    _transition?.removeStatusListener(_leave);
    _check.state.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(14);
    return ValueListenableBuilder(
      valueListenable: _check.state,
      builder: (context, state, _) {
        final open = state == TurnstileState.needsPerson;
        return Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: colors.surface, borderRadius: corners),
            foregroundDecoration: BoxDecoration(
              borderRadius: corners,
              border: Border.all(color: open ? colors.primary : colors.lineStrong, width: open ? 2 : 1),
            ),
            child: Stack(
              children: [
                // Always laid out, because the check also works while the row covers it.
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: 6,
                  height: _boxHeight,
                  child: ExcludeSemantics(
                    excluding: !open,
                    child: IgnorePointer(ignoring: !open, child: _holds ? _box() : null),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ColoredBox(color: colors.surface, child: _row(colors, state)),
                    Opening(
                      child: open ? const SizedBox(height: _boxHeight + 6, width: double.infinity) : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _box() => LayoutBuilder(
    builder: (_, room) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(width: math.max(_boxWidth, room.maxWidth), height: _boxHeight, child: _check.view),
    ),
  );

  Widget _row(AppColors colors, TurnstileState state) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Row(
        children: [
          AppIcon(LucideIcons.shieldCheck, size: 20, color: colors.inkFaint),
          const SizedBox(width: 11),
          Expanded(
            child: Text(switch (state) {
              TurnstileState.needsPerson => 'Tap the box to show that you are a person',
              TurnstileState.failed => 'The security check failed',
              _ => 'Security check',
            }, style: AppType.smallMedium),
          ),
          const SizedBox(width: 8),
          AnimatedSwitcher(
            duration: context.motion(Motion.change),
            transitionBuilder: _fade,
            layoutBuilder: _onlyNew,
            // It starts by itself, so nothing changes between these two.
            child: KeyedSubtree(
              key: ValueKey(state == TurnstileState.idle ? TurnstileState.solving : state),
              child: _end(colors, state),
            ),
          ),
        ],
      ),
    ),
  );

  /// The news is read out at once, not when it can be seen.
  static Widget _fade(Widget child, Animation<double> opacity) =>
      FadeTransition(opacity: opacity, alwaysIncludeSemantics: true, child: child);

  /// What leaves is no longer read out: the card would say that it runs and that it passed.
  static Widget _onlyNew(Widget? current, List<Widget> previous) => Stack(
    alignment: Alignment.centerRight,
    children: [
      for (final end in previous) ExcludeSemantics(key: end.key, child: end),
      ?current,
    ],
  );

  Widget _end(AppColors colors, TurnstileState state) => switch (state) {
    TurnstileState.idle || TurnstileState.solving => Semantics(
      label: 'Running',
      child: OrbitSpinner(color: colors.inkFaint),
    ),
    TurnstileState.needsPerson => const SizedBox.shrink(),
    TurnstileState.solved => Row(
      children: [
        AppIcon(LucideIcons.check, size: 16, stroke: 2.8, color: colors.success),
        const SizedBox(width: 5),
        Text('Passed', style: AppType.smallStrong.copyWith(color: colors.success)),
      ],
    ),
    TurnstileState.failed => LinkButton('Try again', onTap: _check.prepare),
  };
}
