import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Lets a row that came live slide in from above, while the rows under it make room. A row that was already there is simply there.
class NewRow extends StatefulWidget {
  const NewRow({required this.isNew, required this.child, super.key});

  /// Read once, when the row is first built. A list that throws its rows away while they are out of sight says it only until the
  /// row was shown, or it would slide in again.
  final bool isNew;
  final Widget child;

  @override
  State<NewRow> createState() => _NewRowState();
}

class _NewRowState extends State<NewRow> with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: Motion.enter,
    value: widget.isNew ? 0 : 1,
  );
  late final CurvedAnimation _shown = CurvedAnimation(parent: _in, curve: Motion.enterCurve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.isCompleted) return;
    context.stillMotion ? _in.value = 1 : _in.forward();
  }

  @override
  void dispose() {
    _shown.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _shown,
    // The lower edge of the row leads, so that it slides out from under the edge above.
    alignment: Alignment.bottomCenter,
    child: FadeTransition(opacity: _shown, child: widget.child),
  );
}
