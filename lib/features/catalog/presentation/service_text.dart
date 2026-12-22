import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';

/// What staff wrote in Markdown, as calm text: its headings, lists, bold words and links, and none of its signs.
class StaffText extends StatelessWidget {
  const StaffText(this.markdown, {super.key, this.folds = false});

  final String markdown;

  /// Whether a long text shows its beginning first, so that it does not push the rest of the page away.
  final bool folds;

  @override
  Widget build(BuildContext context) {
    final blocks = blocksOf(markdown);
    final shown = folds ? _beginning(blocks) : blocks.length;
    return shown == blocks.length ? _Blocks(blocks) : _Folded(blocks.sublist(0, shown), blocks.sublist(shown));
  }

  /// How many blocks stand there at first: all of a text that is only a little longer.
  static int _beginning(List<StaffBlock> blocks) {
    const enough = 320, folded = 260;
    var read = 0;
    for (var i = 0; i < blocks.length; i++) {
      read += blocks[i].text.length;
      final left = blocks.skip(i + 1).fold(0, (sum, block) => sum + block.text.length);
      if (read >= enough && left >= folded) return i + 1;
    }
    return blocks.length;
  }
}

class _Folded extends StatefulWidget {
  const _Folded(this.beginning, this.rest);

  final List<StaffBlock> beginning;
  final List<StaffBlock> rest;

  @override
  State<_Folded> createState() => _FoldedState();
}

class _FoldedState extends State<_Folded> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Blocks(widget.beginning),
      Opening(
        child: _open
            ? Padding(
                padding: const EdgeInsets.only(top: _Blocks.gap),
                child: _Blocks(widget.rest),
              )
            : null,
      ),
      LinkButton(_open ? 'Show less' : 'Show all', onTap: () => setState(() => _open = !_open)),
    ],
  );
}

class _Blocks extends StatelessWidget {
  const _Blocks(this.blocks);

  static const gap = 10.0;

  final List<StaffBlock> blocks;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (index, block) in blocks.indexed)
        Padding(
          padding: EdgeInsets.only(
            // The points of one list stand closer together.
            top: index == 0 ? 0 : (block.mark != null && blocks[index - 1].mark != null ? 4 : gap),
          ),
          child: switch (block) {
            StaffBlock(:final mark?) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 18),
                  child: ExcludeSemantics(
                    excluding: mark == _dot,
                    child: Text('$mark ', style: AppType.body.tabular.copyWith(color: context.colors.inkFaint)),
                  ),
                ),
                Expanded(child: _Words(block)),
              ],
            ),
            StaffBlock(isHeading: true) => Heading(_Words(block)),
            _ => _Words(block),
          },
        ),
    ],
  );
}

/// The words of one block. A link leads on only when it is safe to follow; else it is plain text.
class _Words extends ConsumerStatefulWidget {
  const _Words(this.block);

  final StaffBlock block;

  @override
  ConsumerState<_Words> createState() => _WordsState();
}

class _WordsState extends ConsumerState<_Words> {
  final _taps = <TapGestureRecognizer>[];

  void _forgetTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _forgetTaps();
    super.dispose();
  }

  InlineSpan _span(StaffWords words) {
    final strong = words.isStrong ? const TextStyle(fontWeight: FontWeight.w600) : null;
    final address = words.address;
    final destination = address == null ? null : ref.read(appLinksProvider).fromStaffLink(address);
    if (destination == null) return TextSpan(text: words.text, style: strong);
    final tap = TapGestureRecognizer()..onTap = () => Go.of(context).to(destination);
    _taps.add(tap);
    return TextSpan(
      text: words.text,
      recognizer: tap,
      style: TextStyle(color: context.colors.accentInk, fontWeight: FontWeight.w600),
    );
  }

  @override
  Widget build(BuildContext context) {
    _forgetTaps();
    final colors = context.colors;
    return Text.rich(
      TextSpan(children: [for (final words in wordsOf(widget.block.text)) _span(words)]),
      style: widget.block.isHeading
          ? AppType.bodyStrong.copyWith(color: colors.ink)
          : AppType.body.copyWith(color: colors.inkSoft),
    );
  }
}

/// A paragraph, a heading, or a point of a list with its [mark].
@immutable
final class StaffBlock {
  const StaffBlock(this.text, {this.isHeading = false, this.mark});

  /// Still with the signs of [wordsOf] in it.
  final String text;
  final bool isHeading;

  /// [_dot] or the number of the point.
  final String? mark;
}

const _dot = '•';

/// A run of words of one kind.
typedef StaffWords = ({String text, bool isStrong, String? address});

final _lineEnd = RegExp(r'\r\n?|<br\s*/?>|</(?:p|div|li|h[1-6]|tr)>', caseSensitive: false);
final _pointTag = RegExp(r'<li\b[^>]*>', caseSensitive: false);
final _tag = RegExp(
  r'</?(?:a|b|big|center|code|div|em|font|h[1-6]|hr|i|img|li|ol|p|pre|small|span|strong|table|tbody|td|th|thead|tr|u|ul)\b[^>]*>',
  caseSensitive: false,
);
final _fence = RegExp(r'^\s{0,3}(?:```|~~~)');
final _rule = RegExp(r'^\s*(?:([-*_=])\s*)(?:\1\s*){2,}$');
final _heading = RegExp(r'^\s{0,3}#{1,6}\s+(.+?)\s*#*\s*$');
final _point = RegExp(r'^\s*[-*+•]\s+(.+)$');
final _numbered = RegExp(r'^\s*(\d{1,3})[.)]\s+(.+)$');
final _quote = RegExp(r'^\s{0,3}>\s?');
final _tableRule = RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(?:\|\s*:?-{2,}:?\s*)*\|?\s*$');

/// The blocks of a Markdown text. A single line break stays one: staff write lists of models that way.
List<StaffBlock> blocksOf(String markdown) {
  final blocks = <StaffBlock>[];
  final paragraph = <String>[];
  void endParagraph() {
    if (paragraph.isNotEmpty) blocks.add(StaffBlock(paragraph.join('\n')));
    paragraph.clear();
  }

  final text = markdown.replaceAll(_lineEnd, '\n').replaceAll(_pointTag, '\n- ').replaceAll(_tag, '');
  for (final raw in text.split('\n')) {
    final line = raw.replaceFirst(_quote, '').trimRight();
    if (line.trim().isEmpty || _fence.hasMatch(line) || _rule.hasMatch(line) || _tableRule.hasMatch(line)) {
      endParagraph();
    } else if (_heading.firstMatch(line) case final heading?) {
      endParagraph();
      blocks.add(StaffBlock(heading[1]!, isHeading: true));
    } else if (_point.firstMatch(line) case final point?) {
      endParagraph();
      blocks.add(StaffBlock(point[1]!, mark: _dot));
    } else if (_numbered.firstMatch(line) case final point?) {
      endParagraph();
      blocks.add(StaffBlock(point[2]!, mark: '${point[1]}.'));
    } else if (line.trim() case final row when row.length > 1 && row.startsWith('|') && row.endsWith('|')) {
      paragraph.add(row.substring(1, row.length - 1).split('|').map((cell) => cell.trim()).join(' · '));
    } else {
      paragraph.add(line.trim());
    }
  }
  endParagraph();
  return blocks;
}

final _inline = RegExp(
  r'!?\[([^\]]*)\]\(\s*<?([^\s)>]+)>?(?:\s+"[^"]*")?\s*\)'
  r'|<?(https?://[^\s<>()]*[^\s<>().,;:!?])>?'
  // No dial code (*#06#) is a pair of signs around words.
  r'|(\*\*|__)(?=[^\s*#])(.+?)(?<=\S)\4'
  r'|`+([^`]+)`+',
);
final _slanted = RegExp(r'(?<![\p{L}\d*])\*(?=\p{L})([^*\n]+?)(?<=\S)\*(?![\p{L}\d*#])', unicode: true);
final _underlined = RegExp(r'(?<![\p{L}\d_])_(?=\p{L})([^_\n]+?)(?<=\S)_(?![\p{L}\d_])', unicode: true);
final _struck = RegExp(r'~~(.+?)~~');
final _escaped = RegExp(r'\\([\\`*_{}\[\]()#+\-.!|>~])');
const _entities = {'&nbsp;': ' ', '&lt;': '<', '&gt;': '>', '&quot;': '"', '&#39;': "'", '&amp;': '&'};

/// The words of a block without the signs around them: bold ones, links and everything else.
List<StaffWords> wordsOf(String text, {bool isStrong = false}) {
  final words = <StaffWords>[];
  void add(String part, {String? address}) {
    if (part.isNotEmpty) words.add((text: part, isStrong: isStrong, address: address));
  }

  var end = 0;
  for (final match in _inline.allMatches(text)) {
    add(_plain(text.substring(end, match.start)));
    end = match.end;
    if (match[2] case final address?) {
      // A picture is not shown here, only what it is called.
      add(wordsOf(match[1]!).map((words) => words.text).join(), address: match[0]!.startsWith('!') ? null : address);
    } else if (match[3] case final address?) {
      add(address, address: address);
    } else if (match[5] case final strong?) {
      words.addAll(wordsOf(strong, isStrong: true));
    } else {
      add(match[6]!);
    }
  }
  add(_plain(text.substring(end)));
  return words;
}

String _plain(String text) {
  var plain = text;
  for (final sign in [_slanted, _underlined, _struck, _escaped]) {
    plain = plain.replaceAllMapped(sign, (match) => match[1]!);
  }
  for (final MapEntry(key: name, value: sign) in _entities.entries) {
    plain = plain.replaceAll(name, sign);
  }
  return plain;
}
