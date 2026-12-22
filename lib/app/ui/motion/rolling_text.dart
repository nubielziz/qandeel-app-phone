import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// A finished text, an amount for example, whose digits roll to their new values when the text changes.
///
/// Only the characters are compared: the amount itself never becomes a number here.
class RollingText extends StatefulWidget {
  const RollingText(this.text, {required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  State<RollingText> createState() => _RollingTextState();
}

class _RollingTextState extends State<RollingText> with SingleTickerProviderStateMixin {
  late final AnimationController _roll = AnimationController(vsync: this, duration: Motion.roll, value: 1)
    ..addStatusListener((status) {
      if (status.isCompleted) setState(() {});
    });
  late final CurvedAnimation _turn = CurvedAnimation(parent: _roll, curve: Motion.enterCurve);

  /// The digit each place shows, from the right: it may stand between two while it rolls. Null for a sign.
  List<double?> _from = const [];
  List<double?> _to = const [];

  static List<double?> _digits(String text) => [
    for (final sign in text.characters.toList().reversed)
      if (int.tryParse(sign) case final digit?) digit.toDouble() else null,
  ];

  @override
  void initState() {
    super.initState();
    _to = _digits(widget.text);
  }

  @override
  void didUpdateWidget(RollingText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    final shown = [for (var i = 0; i < _to.length; i++) _shownAt(i)];
    _to = _digits(widget.text);
    _from = [for (var i = 0; i < _to.length; i++) i < shown.length ? shown[i] : null];
    if (context.stillMotion) {
      _roll.value = 1;
    } else {
      _roll.forward(from: 0);
    }
  }

  double? _shownAt(int place) {
    final to = _to[place];
    final from = place < _from.length ? _from[place] : null;
    if (to == null || from == null) return to;
    return from + (to - from) * _turn.value;
  }

  @override
  void dispose() {
    _turn.dispose();
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style.tabular);
    final still = Text(widget.text, style: style, maxLines: 1, softWrap: false);
    // A long amount in a large text gets smaller before a digit is cut off.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: _roll.isCompleted
          ? still
          : Semantics(
              label: widget.text,
              excludeSemantics: true,
              child: CustomPaint(
                foregroundPainter: _RollPainter(
                  this,
                  style: style,
                  scaler: MediaQuery.textScalerOf(context),
                  direction: Directionality.of(context),
                ),
                // Keeps the place of the new text; the digits are painted over it.
                child: Opacity(opacity: 0, child: still),
              ),
            ),
    );
  }
}

class _RollPainter extends CustomPainter {
  _RollPainter(this.state, {required this.style, required this.scaler, required this.direction})
    : text = state.widget.text,
      super(repaint: state._turn);

  final _RollingTextState state;
  final String text;
  final TextStyle style;
  final TextScaler scaler;
  final TextDirection direction;

  late final TextPainter _whole = _painter(text)..layout();
  late final Map<String, TextPainter> _signs = {};

  TextPainter _painter(String text) => TextPainter(
    text: TextSpan(text: text, style: style),
    textScaler: scaler,
    textDirection: direction,
    maxLines: 1,
  );

  TextPainter _sign(String sign) => _signs.putIfAbsent(sign, () => _painter(sign)..layout());

  @override
  void paint(Canvas canvas, Size size) {
    final line = _whole.height;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(-line / 4, 0, _whole.width + line / 2, line));
    for (var i = 0; i < text.length; i++) {
      final left = _whole.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dx;
      final shown = state._shownAt(text.length - 1 - i);
      if (shown == null) {
        _sign(text[i]).paint(canvas, Offset(left, 0));
        continue;
      }
      // The digit that leaves moves up and the next one follows it, as on a counter.
      final digit = shown.floor();
      final passed = shown - digit;
      _sign('${digit % 10}').paint(canvas, Offset(left, -passed * line));
      if (passed > 0) _sign('${(digit + 1) % 10}').paint(canvas, Offset(left, (1 - passed) * line));
    }
    canvas.restore();
  }

  /// The text and its look are compared by the widget; between two builds only the digits move.
  @override
  bool shouldRepaint(_RollPainter old) => true;
}
