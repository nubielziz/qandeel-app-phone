import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/common/form_frame.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/code_boxes.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/two_step_frame.dart';

/// The step of a sign-in that asks for the code of the authenticator app. The app shows it while the session waits for
/// it.
class TwoStepPage extends ConsumerStatefulWidget {
  const TwoStepPage({super.key});

  @override
  ConsumerState<TwoStepPage> createState() => _TwoStepPageState();
}

class _TwoStepPageState extends ConsumerState<TwoStepPage> {
  static const _box = 'code';

  /// The width from which the boxes and the keys can stand beside each other.
  static const _twoColumns = 600.0;

  final _boxes = FormBoxes(const [_box]);
  String _code = '';

  /// A code that is on its way stays as it is.
  void _type(String code) {
    if (ref.read(signInCodeProvider).isRunning) return;
    setState(() {
      _code = code;
      _boxes.changed(_box);
    });
  }

  void _answered(ActionState<void> state) => setState(() {
    _boxes.follow(state.failure);
    // A wrong code is typed again from its start; one that could not be sent stays for another try.
    if (_boxes[_box] != null) _code = '';
  });

  @override
  Widget build(BuildContext context) {
    ref.listen(signInCodeProvider, (_, state) => _answered(state));
    final busy = ref.watch(signInCodeProvider).isRunning;
    return SignInStepFrame(
      child: LayoutBuilder(
        builder: (context, room) {
          // A phone on its side has no room for the boxes over the keys: they stand beside each other.
          final beside = room.maxWidth > room.maxHeight && room.maxWidth >= _twoColumns;
          final heights = _Heights(context, room.maxHeight, beside: beside);
          final refusal = Refusal.of(_boxes.refusal, padding: const EdgeInsets.only(bottom: 14));
          final boxes = Padding(
            padding: const EdgeInsets.fromLTRB(AppPage.side, 8, AppPage.side, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormHead(
                  'Two-step verification',
                  'Open your authenticator app and enter the 6-digit code for your IMEI-HUB account.',
                  gap: 8,
                  after: 24 * heights.spaces,
                ),
                CodeBoxes(code: _code, onPaste: _type, error: _boxes[_box], attempt: _boxes.attempt),
                if (beside) refusal,
              ],
            ),
          );
          final keys = Padding(
            padding: EdgeInsets.fromLTRB(AppPage.side, 0, AppPage.side, heights.end),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!beside) refusal,
                AppButton(
                  'Verify and sign in',
                  busy: busy,
                  onTap: _code.length < CodeBoxes.length
                      ? null
                      : () => unawaited(ref.read(signInCodeProvider.notifier).submit(_code)),
                ),
                SizedBox(height: 16 * heights.spaces),
                Keypad(
                  keyHeight: heights.key,
                  onDigit: (digit) => _type(CodeBoxes.typed(_code, digit)),
                  onDelete: () => _type(CodeBoxes.deleted(_code)),
                ),
              ],
            ),
          );
          final whole = BoxConstraints(minHeight: room.maxHeight);
          return SingleChildScrollView(
            // Where not everything fits, the boxes and the keys are what is seen first.
            reverse: true,
            child: beside
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final part in [boxes, keys])
                        Expanded(
                          child: ConstrainedBox(constraints: whole, child: part),
                        ),
                    ],
                  )
                : ConstrainedBox(
                    constraints: whole,
                    child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [boxes, keys]),
                  ),
          );
        },
      ),
    );
  }
}

/// The heights that let the words, the boxes and the keys stand on a small phone together: first the keys give way, then
/// the spaces.
final class _Heights {
  _Heights(BuildContext context, double room, {required bool beside})
    : end = 10 + MediaQuery.viewPaddingOf(context).bottom {
    final button = math.max(52, context.lineOf(AppType.button) + 18);
    final over = beside ? 0 : 16 + context.lineOf(AppType.largeTitle) + 2 * context.lineOf(AppType.body) + _boxes;
    final free = room - over - button - _gaps - end;
    key = ((free - _spaces) / 4).clamp(48, 68);
    spaces = ((free - 4 * key) / _spaces).clamp(0.5, 1);
  }

  /// The six boxes with "Paste the code" under them.
  static const _boxes = 120.0;

  /// Between the rows of the keys.
  static const _gaps = 3 * 8;

  /// Under the words and under the button.
  static const _spaces = 24 + 16;

  /// Under the last row.
  final double end;
  late final double key;

  /// How much of these spaces is left.
  late final double spaces;
}
