import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/form_boxes.dart';
import 'package:imei_hub/app/ui/motion/calm.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// The body of a page with a form: the boxes scroll, and the button stays under them and over the keyboard, with why the form was
/// refused above it.
///
/// The boxes always keep some room. The refusal takes a third of the page at most and scrolls when it needs more, and it waits
/// while the keyboard is open. On a phone that lies on its side the button ends the form instead of staying. The button takes no
/// tap in its first moment, nor in that of a new [refusal]: it can mean something else by then.
class FormFrame extends StatelessWidget {
  const FormFrame({
    required Widget this._child,
    required this.button,
    super.key,
    this.refusal,
    this.hint,
    this.last,
    this.padding = const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 24),
  }) : _scroll = null;

  /// For a page that does more with its scrolling: [scroll] gets what ends it on a low screen, else null.
  const FormFrame.around({
    required Widget Function(Widget? end) this._scroll,
    required this.button,
    super.key,
    this.refusal,
    this.hint,
    this.last,
  }) : _child = null,
       padding = EdgeInsets.zero;

  /// The height under which a bar would take the room of the boxes.
  static const _low = 480;

  final Widget? _child;
  final Widget Function(Widget? end)? _scroll;
  final EdgeInsets padding;

  /// Null while the page has nothing to send. Its bar opens and closes.
  final Widget? button;

  /// Without a padding of its own.
  final Refusal? refusal;

  /// A line over the button, which gives its room to the keyboard and to a [refusal].
  final Widget? hint;

  /// The small print under the button, which gives its room to the keyboard.
  final Widget? last;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Runs again whenever the keyboard moves. The distances inside a page no longer tell its height.
    builder: (context, room) {
      final typing = View.of(context).viewInsets.bottom > 0;
      final low = MediaQuery.sizeOf(context).height < _low;
      final end = low && button != null
          ? Padding(
              padding: EdgeInsets.fromLTRB(
                AppPage.side,
                0,
                AppPage.side,
                10 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              child: Calm(signal: refusal?.sentence, child: _end(context, typing: false)),
            )
          : null;
      return Column(
        children: [
          Expanded(
            child: BoxInView(
              child:
                  _scroll?.call(end) ??
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(padding: padding, child: _child),
                        ?end,
                      ],
                    ),
                  ),
            ),
          ),
          if (!low)
            NoticeFloor(
              onKeyboard: true,
              child: Opening(
                child: button == null
                    ? null
                    : Calm(
                        signal: refusal?.sentence,
                        child: BottomBar(
                          child: _end(context, typing: typing, most: room.maxHeight / 3),
                        ),
                      ),
              ),
            ),
        ],
      );
    },
  );

  Widget _end(BuildContext context, {required bool typing, double most = double.infinity}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if ((typing || refusal?.sentence != null ? null : hint) case final hint?)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: hint),
      if (refusal case final refusal?)
        // It keeps its place in the tree, so that it gives its touch only once.
        Offstage(
          offstage: typing,
          child: Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: most),
                child: SingleChildScrollView(child: refusal),
              ),
              Opening(child: refusal.sentence == null ? null : const SizedBox(height: 12, width: double.infinity)),
            ],
          ),
        ),
      ?button,
      Opening(
        child: switch (last) {
          final last? when !typing => Container(
            width: double.infinity,
            padding: const EdgeInsets.only(top: 9),
            child: DefaultTextStyle.merge(
              style: AppType.caption.copyWith(color: context.colors.inkFaint),
              textAlign: TextAlign.center,
              child: last,
            ),
          ),
          _ => null,
        },
      ),
    ],
  );
}

/// The name of a page and what it is for, over its form.
class FormHead extends StatelessWidget {
  const FormHead(this.title, this.text, {super.key, this.gap = 6, this.after = 20});

  final String title;
  final String text;
  final double gap;
  final double after;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: after),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading.page(Text(title, style: AppType.largeTitle)),
        SizedBox(height: gap),
        Text(text, style: AppType.body.copyWith(color: context.colors.inkSoft)),
      ],
    ),
  );
}
