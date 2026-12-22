import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/code_boxes.dart';
import 'package:imei_hub/app/ui/parts/keypad.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/auth/presentation/sign_up_parts.dart';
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

  final _answer = FormAnswer(const [_box]);
  String _code = '';

  /// A code that is on its way stays as it is.
  void _type(String code) {
    if (ref.read(signInCodeProvider).isRunning) return;
    setState(() {
      _code = code;
      _answer.changed(_box);
    });
  }

  void _answered(ActionState<void> state) => setState(() {
    _answer.follow(state);
    // A wrong code is typed again from its start; one that could not be sent stays for another try.
    if (_answer.errors.isNotEmpty) _code = '';
  });

  @override
  Widget build(BuildContext context) {
    ref.listen(signInCodeProvider, (_, state) => _answered(state));
    final busy = ref.watch(signInCodeProvider).isRunning;
    return SignInStepFrame(
      child: LayoutBuilder(
        builder: (context, room) {
          final measures = _Measures(context, room.maxHeight);
          final boxes = Padding(
            padding: const EdgeInsets.fromLTRB(AppPage.side, 8, AppPage.side, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormHead(
                  'Two-step verification',
                  'Open your authenticator app and enter the 6-digit code for your IMEI-HUB account.',
                  gap: 8,
                  after: measures.afterWords,
                ),
                CodeBoxes(code: _code, onPaste: _type, error: _answer.errors[_box], attempt: _answer.attempt),
              ],
            ),
          );
          final keys = Padding(
            padding: EdgeInsets.fromLTRB(AppPage.side, 0, AppPage.side, measures.end),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RefusalRoom(_answer.refusal, height: measures.refusal),
                AppButton(
                  'Verify and sign in',
                  busy: busy,
                  onTap: _code.length < CodeBoxes.length
                      ? null
                      : () => unawaited(ref.read(signInCodeProvider.notifier).submit(_code)),
                ),
                SizedBox(height: measures.underButton),
                Keypad(
                  keyHeight: measures.key,
                  onDigit: (digit) => _type(CodeBoxes.typed(_code, digit)),
                  onDelete: () => _type(CodeBoxes.deleted(_code)),
                ),
              ],
            ),
          );
          if (!measures.standing) return SingleChildScrollView(child: Column(children: [boxes, keys]));
          return Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, room) => SingleChildScrollView(
                    // Where the words are longer than the room, the boxes are what is seen first.
                    reverse: true,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: room.maxHeight),
                      child: Align(alignment: Alignment.topCenter, heightFactor: 1, child: boxes),
                    ),
                  ),
                ),
              ),
              keys,
            ],
          );
        },
      ),
    );
  }
}

/// The heights that let the words, the boxes and the keys stand on the phone together: first the keys give way, then
/// two of the spaces.
final class _Measures {
  _Measures(BuildContext context, double room) {
    end = 10 + MediaQuery.viewPaddingOf(context).bottom;
    final button = math.max(52, context.lineOf(AppType.button) + 18);
    final words = 8 + context.lineOf(AppType.largeTitle) + 8 + 2 * context.lineOf(AppType.body);
    final free = room - words - _boxes - button - _gaps - end;
    key = ((free - 40) / 4).clamp(_lowest, 68);
    final loose = ((free - 4 * _lowest) / 40).clamp(0.5, 1.0);
    afterWords = 24 * loose;
    underButton = 16 * loose;

    final spare = room - button - underButton - 4 * key - _gaps - end;
    standing = spare >= _boxes;
    refusal = standing ? math.min(spare, room / 3) : double.infinity;
  }

  /// The six boxes with "Paste the code" under them.
  static const _boxes = 120.0;

  /// Between the rows of the keys.
  static const _gaps = 3 * 8;
  static const _lowest = 48.0;

  late final double end;
  late final double key;
  late final double afterWords;
  late final double underButton;

  /// How high a refusal may be.
  late final double refusal;

  /// False on a phone on its side: it has no room for the boxes over the keys.
  late final bool standing;
}
