import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Opens the room for a message under something and fades it in; closes it again when [child] is null.
class Opening extends StatefulWidget {
  const Opening({required this.child, super.key});

  final Widget? child;

  @override
  State<Opening> createState() => _OpeningState();
}

class _OpeningState extends State<Opening> with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: Motion.change,
    reverseDuration: Motion.exit,
    value: widget.child == null ? 0 : 1,
  )..addStatusListener(_forget);
  late final CurvedAnimation _shown = CurvedAnimation(
    parent: _open,
    curve: Motion.enterCurve,
    reverseCurve: Motion.exitBackCurve,
  );

  /// Stays readable while its room closes.
  late Widget? _last = widget.child;

  /// Once the room is closed its content is gone: the next one must not start from it.
  void _forget(AnimationStatus status) {
    if (status.isDismissed && widget.child == null && _last != null) setState(() => _last = null);
  }

  @override
  void didUpdateWidget(Opening old) {
    super.didUpdateWidget(old);
    if (widget.child case final child?) _last = child;
    if ((old.child == null) == (widget.child == null)) return;
    if (context.stillMotion) {
      _open.value = widget.child == null ? 0 : 1;
    } else {
      widget.child == null ? _open.reverse() : _open.forward();
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _shown,
    alignment: Alignment.topLeft,
    child: FadeTransition(
      opacity: _shown,
      child: ExcludeSemantics(
        excluding: widget.child == null,
        child: _last ?? const SizedBox(width: double.infinity),
      ),
    ),
  );
}
