import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/svg_path.dart';

/// The QR code of the set-up, painted from the picture the API sends as SVG text.
///
/// Only the shapes such a picture is made of are read: straight paths on a square of modules. Anything else gives no code,
/// because one that is painted in part would lead nowhere.
@immutable
final class QrCode {
  const QrCode._(this._modules, this._shapes);

  static final _box = RegExp(r'viewBox="0 0 (\d+) (\d+)"');
  static final _tag = RegExp('<path([^>]*?)/?>');
  static final _attribute = RegExp('([a-z-]+)="([^"]*)"');
  static final _frame = RegExp('</?svg[^>]*>|</path>');

  /// Moves and straight lines, all the modules of a code need.
  static final _straight = RegExp('^M$_pair(?:[Mm]$_pair|[HhVv]$_number|[Zz])+\$');
  static const _number = r' ?-?\d+(?:\.\d+)?';
  static const _pair = '$_number(?:[ ,]|(?=-))$_number';

  /// The square behind the code.
  static const _whites = {'#fff', '#ffffff', 'white'};

  static QrCode? read(String svg) {
    final box = _box.firstMatch(svg);
    if (box == null || box[1] != box[2]) return null;
    if (svg.replaceAll(_tag, '').replaceAll(_frame, '').trim().isNotEmpty) return null;
    final shapes = <(Path, PaintingStyle)>[];
    for (final tag in _tag.allMatches(svg)) {
      final values = {for (final value in _attribute.allMatches(tag[1]!)) value[1]!: value[2]!};
      final (stroke, data) = (values['stroke'], values['d']);
      if (data == null || !_straight.hasMatch(data) || values.containsKey('transform')) return null;
      if (stroke == null && _whites.contains(values['fill']?.toLowerCase())) continue;
      shapes.add((parseSvgPath(data), stroke == null ? PaintingStyle.fill : PaintingStyle.stroke));
    }
    return shapes.isEmpty ? null : QrCode._(int.parse(box[1]!), shapes);
  }

  final int _modules;
  final List<(Path, PaintingStyle)> _shapes;
}

/// Shows a [QrCode] with its quiet margin, black on white in both themes: a camera cannot read it the other way round.
class QrPicture extends StatelessWidget {
  const QrPicture(this.code, {required this.size, super.key});

  static const ground = Color(0xffffffff);
  static const _ink = Color(0xff000000);

  final QrCode code;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'QR code to add this account to your authenticator app',
    child: CustomPaint(size: Size.square(size), painter: _QrPainter(code)),
  );
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.code);

  final QrCode code;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = QrPicture.ground)
      ..scale(size.width / code._modules);
    for (final (path, style) in code._shapes) {
      canvas.drawPath(
        path,
        Paint()
          ..color = QrPicture._ink
          ..style = style
          ..strokeWidth = 1
          // Smooth edges would leave light lines between the rows.
          ..isAntiAlias = false,
      );
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.code != code;
}
