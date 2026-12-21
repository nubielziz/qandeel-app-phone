import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// One part or one motion of the gallery, with a button that plays it again.
class Demo extends StatefulWidget {
  const Demo(this.title, {required this.builder, super.key, this.note, this.replays = false, this.keepsState = false});

  final String title;
  final String? note;

  /// Gets the number of the round, which grows with every replay.
  final Widget Function(BuildContext context, int round) builder;
  final bool replays;

  /// Whether a replay only changes the round, for parts that move from one state to the next.
  final bool keepsState;

  @override
  State<Demo> createState() => _DemoState();
}

class _DemoState extends State<Demo> {
  int _round = 0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.replays ? 48 : 32),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: AppType.smallStrong),
                    if (widget.note case final note?)
                      Text(note, style: AppType.caption.copyWith(color: context.colors.inkFaint)),
                  ],
                ),
              ),
              if (widget.replays)
                AppIconButton(
                  LucideIcons.rotateCcw,
                  label: 'Replay ${widget.title}',
                  size: 20,
                  color: context.colors.accentInk,
                  onTap: () => setState(() => _round++),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        KeyedSubtree(key: widget.keepsState ? null : ValueKey(_round), child: widget.builder(context, _round)),
      ],
    ),
  );
}

/// A page of the gallery with its demos under each other.
class DemoPage extends StatelessWidget {
  const DemoPage(this.title, this.demos, {super.key});

  final String title;
  final List<Widget> demos;

  @override
  Widget build(BuildContext context) => AppPage(
    bar: TopBar(title),
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AppPage.side, 8, AppPage.side, 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: demos),
    ),
  );
}
