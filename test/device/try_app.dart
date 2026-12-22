import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'example_shop.dart';
import 'hand.dart';
import 'way.dart';

/// Tries a release build on the emulator that `adb` is connected to: `try_app <apk> <folder>`, from the root of the repository.
///
/// The build is made with `config/development.json`, so its API is the [ExampleShop] of this program. The folder gets a picture
/// of every page, the log of the phone and a report. The exit code tells whether the whole way was walked without an error.
Future<void> main(List<String> arguments) async {
  final [apk, path] = arguments;
  final folder = Directory(path)..createSync(recursive: true);
  final report = <String>[];
  void note(String line) {
    report.add(line);
    stdout.writeln(line);
  }

  final hand = _AdbHand(folder);
  final shop = await ExampleShop.open();
  var isWhole = false;
  try {
    await hand.prepare(apk, shop.port);
    note(
      'Android ${await hand.shell('getprop ro.build.version.release')}, ${hand.size.x.round()} x ${hand.size.y.round()}',
    );
    note('First start: ${await hand.start()} ms');
    await walk(hand, shop, onStep: (step) => note('ok   $step'));
    await _otherLooks(hand);
    note('ok   dark, large text and lying down');
    note('Starts after it: ${[for (var i = 0; i < 3; i++) await hand.start()].join(', ')} ms');
    isWhole = true;
  } on Object catch (error, stack) {
    note('FAIL $error\n$stack');
    await hand.shoot('failed');
  }
  note('Anti-bot token at the last sign-in: ${shop.humanToken}');
  final log = await hand.adb(['logcat', '-d', '-v', 'time']);
  File('$path/logcat.txt').writeAsStringSync(log);
  final errors = [
    for (final line in const LineSplitter().convert(log))
      if (line.contains('E/flutter') || line.contains('FATAL EXCEPTION') || line.contains('F/libc')) line,
  ];
  note(errors.isEmpty ? 'No error in the log of the phone' : 'Errors in the log of the phone:\n${errors.join('\n')}');
  File('$path/requests.txt').writeAsStringSync(shop.log.join('\n'));
  File('$path/report.txt').writeAsStringSync(report.join('\n'));
  await shop.close();
  exit(isWhole && errors.isEmpty ? 0 : 1);
}

/// The welcome page and the home page of a visitor as other people have their phones.
Future<void> _otherLooks(_AdbHand hand) async {
  await hand.shell('cmd uimode night yes');
  await hand.look(const Duration(seconds: 2));
  await hand.shoot('20-dark-welcome');
  await hand.tap('Browse services');
  await hand.sees('How it works');
  await hand.look(const Duration(seconds: 2));
  await hand.shoot('21-dark-home');
  await hand.shell('settings put system font_scale 1.5');
  await hand.look(const Duration(seconds: 3));
  await hand.sees('Home');
  await hand.shoot('22-large-text');
  await hand.shell('settings put system font_scale 1.0');
  await hand.shell('settings put system accelerometer_rotation 0');
  await hand.shell('settings put system user_rotation 1');
  await hand.look(const Duration(seconds: 3));
  await hand.sees('Home');
  await hand.shoot('23-lying-down');
  await hand.shell('settings put system user_rotation 0');
  await hand.shell('cmd uimode night no');
  await hand.look(const Duration(seconds: 2));
}

final class _AdbHand extends Hand {
  _AdbHand(this.folder);

  static const _app = 'com.imeihub.app';

  final Directory folder;
  Point<double> _size = const Point(1080, 2400);

  @override
  Point<double> get size => _size;

  Future<List<int>> _run(List<String> arguments) async {
    final process = await Process.start('adb', arguments);
    final errors = process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    final output = await process.stdout.expand((bytes) => bytes).toList();
    if (await process.exitCode != 0) throw StateError('adb ${arguments.join(' ')}: ${await errors}');
    return output;
  }

  Future<String> adb(List<String> arguments) async =>
      const Utf8Decoder(allowMalformed: true).convert(await _run(arguments)).trim();

  Future<String> shell(String command) => adb(['shell', command]);

  /// Installs the build. What it knows as `localhost:3100` leads to [port] of this machine.
  Future<void> prepare(String apk, int port) async {
    await adb(['install', '-r', apk]);
    await adb(['reverse', 'tcp:3100', 'tcp:$port']);
    await adb(['logcat', '-c']);
    final [width, height] = RegExp(r'(\d+)x(\d+)').firstMatch(await shell('wm size'))!.groups([1, 2]);
    _size = Point(double.parse(width!), double.parse(height!));
  }

  /// Starts the app from nothing and gives the milliseconds until its first frame, as the system counts them.
  Future<String> start() async {
    await shell('am force-stop $_app');
    await look(const Duration(seconds: 1));
    final answer = await shell('am start -W -n $_app/.MainActivity');
    return RegExp(r'TotalTime: (\d+)').firstMatch(answer)?.group(1) ?? answer;
  }

  @override
  Future<void> restart() => start();

  @override
  Future<List<Node>> nodes() async {
    // The dump fails while something on screen never rests; the next look asks again.
    final xml = await adb(['exec-out', 'uiautomator dump /dev/tty']).onError<StateError>((_, _) => '');
    return [for (final node in RegExp('<node [^>]*>').allMatches(xml)) ?_nodeOf(node.group(0)!)];
  }

  static Node? _nodeOf(String tag) {
    final values = {
      for (final match in RegExp('([a-z-]+)="([^"]*)"').allMatches(tag)) match.group(1)!: _plain(match.group(2)!),
    };
    final words = [
      for (final name in const ['content-desc', 'text', 'hint'])
        if (values[name] case final value? when value.isNotEmpty) value,
    ];
    final writes = values['class'] == 'android.widget.EditText';
    if (words.isEmpty && !writes) return null;
    final [left, top, right, bottom] = [
      for (final number in RegExp(r'-?\d+').allMatches(values['bounds']!)) double.parse(number.group(0)!),
    ];
    return (
      words: words.join('\n'),
      place: Rectangle(left, top, right - left, bottom - top),
      taps: values['clickable'] == 'true',
      writes: writes,
      isNamed: (values['hint'] ?? '').isNotEmpty || (values['content-desc'] ?? '').isNotEmpty,
    );
  }

  static String _plain(String text) => text
      .replaceAllMapped(RegExp('&#(x?)([0-9a-fA-F]+);'), (match) {
        return String.fromCharCode(int.parse(match.group(2)!, radix: match.group(1)!.isEmpty ? 10 : 16));
      })
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  @override
  Future<void> touch(Point<double> place) => shell('input tap ${place.x.round()} ${place.y.round()}');

  @override
  Future<void> drag(Point<double> from, Point<double> to) =>
      shell('input swipe ${from.x.round()} ${from.y.round()} ${to.x.round()} ${to.y.round()} 400');

  @override
  Future<void> write(String text) async {
    // To the end of the field, and back over whatever it holds.
    await shell('input keyevent 123 ${List.filled(40, '67').join(' ')}');
    await shell("input text '${text.replaceAll(' ', '%s')}'");
  }

  @override
  Future<void> hideKeyboard() async {
    // A field that is complete puts the keyboard away by itself: a "back" then would leave the page.
    await look(const Duration(seconds: 1));
    if ((await shell('dumpsys input_method')).contains('mInputShown=true')) await back();
  }

  @override
  Future<void> back() async {
    await shell('input keyevent 4');
    await look(const Duration(milliseconds: 900));
  }

  @override
  Future<void> look(Duration time) => Future.delayed(time);

  @override
  Future<void> shoot(String name) async =>
      File('${folder.path}/$name.png').writeAsBytesSync(await _run(['exec-out', 'screencap', '-p']));
}
