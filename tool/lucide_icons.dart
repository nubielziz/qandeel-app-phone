import 'dart:io';

/// Writes `lib/app/ui/icons/lucide_icons.dart` from an unpacked `lucide-static` package (the version the shop uses).
///
/// `dart run tool/lucide_icons.dart FOLDER [names to add, for example arrow-left clock]`
///
/// The icons that are already in the file stay. Every shape becomes path data, exactly as Lucide draws it.
void main(List<String> arguments) {
  if (arguments.isEmpty) {
    stderr.writeln('Usage: dart run tool/lucide_icons.dart <folder of lucide-static> [names]');
    exit(64);
  }
  final package = arguments.first;
  final target = File('lib/app/ui/icons/lucide_icons.dart');
  final names = {
    if (target.existsSync())
      for (final match in RegExp("LucideIcon\\('([^']+)'").allMatches(target.readAsStringSync())) match.group(1)!,
    ...arguments.skip(1),
  }.toList()..sort();
  final version = RegExp('"version": "([^"]+)"').firstMatch(File('$package/package.json').readAsStringSync())!.group(1);

  final out = StringBuffer('''
/// One icon of Lucide: its name there and its shapes as path data on a 24 x 24 grid.
final class LucideIcon {
  const LucideIcon(this.name, this.paths);

  final String name;
  final List<String> paths;
}

/// The Lucide icons the app uses, written by `tool/lucide_icons.dart` from lucide-static $version. Never edit them by hand.
abstract final class LucideIcons {
''');
  final constants = <String>[];
  for (final name in names) {
    final svg = File('$package/icons/$name.svg').readAsStringSync();
    final shapes = [
      for (final match in RegExp(r'<(path|circle|ellipse|rect|line|polyline|polygon)\b([^>]*)/>').allMatches(svg))
        _path(match.group(1)!, {
          for (final value in RegExp('([a-z0-9]+)="([^"]*)"').allMatches(match.group(2)!))
            value.group(1)!: value.group(2)!,
        }),
    ];
    final words = name.split('-');
    final constant = words.first + words.skip(1).map((word) => word[0].toUpperCase() + word.substring(1)).join();
    constants.add(constant);
    out.writeln("  static const $constant = LucideIcon('$name', [${shapes.map((shape) => "'$shape'").join(', ')}]);");
  }
  out
    ..writeln('\n  static const all = [${constants.join(', ')}];')
    ..writeln('}');
  target
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(out.toString());
  stdout.writeln('${names.length} icons. Now run: dart format ${target.path}');
}

String _path(String shape, Map<String, String> values) {
  double number(String key) => double.parse(values[key] ?? '0');
  String text(double value) => value == value.roundToDouble() ? '${value.round()}' : '$value';
  String ellipse(double cx, double cy, double rx, double ry) =>
      'M${text(cx - rx)} ${text(cy)}a${text(rx)} ${text(ry)} 0 1 0 ${text(2 * rx)} 0a${text(rx)} ${text(ry)} 0 1 0 ${text(-2 * rx)} 0Z';
  switch (shape) {
    case 'path':
      return values['d']!;
    case 'circle':
      return ellipse(number('cx'), number('cy'), number('r'), number('r'));
    case 'ellipse':
      return ellipse(number('cx'), number('cy'), number('rx'), number('ry'));
    case 'line':
      return 'M${values['x1']} ${values['y1']}L${values['x2']} ${values['y2']}';
    case 'polyline':
      return 'M${values['points']}';
    case 'polygon':
      return 'M${values['points']}Z';
    case 'rect':
      final r = number(values.containsKey('rx') ? 'rx' : 'ry');
      final (x, y, w, h) = (number('x'), number('y'), number('width'), number('height'));
      if (r == 0) return 'M${text(x)} ${text(y)}h${text(w)}v${text(h)}h${text(-w)}Z';
      final (across, down, round) = (text(w - 2 * r), text(h - 2 * r), text(r));
      return 'M${text(x + r)} ${text(y)}h${across}a$round $round 0 0 1 $round ${round}v$down'
          'a$round $round 0 0 1 -$round ${round}h-${across}a$round $round 0 0 1 -$round -${round}v-$down'
          'a$round $round 0 0 1 $round -${round}Z';
  }
  throw StateError('Unknown shape: $shape');
}
