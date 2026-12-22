import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Around buttons that come to where others were. In their first moment they take no tap: it may be the second one of a finger in
/// a hurry, which was meant for what stood there before. A quick series of taps stays one, however long it is. They look as always
/// meanwhile, and a drag goes on to what is around them.
class Calm extends StatefulWidget {
  const Calm({required this.child, super.key, this.signal});

  /// What the buttons belong to: with another one the moment begins again. It does not when there is none any more.
  final Object? signal;
  final Widget child;

  @override
  State<Calm> createState() => _CalmState();
}

class _CalmState extends State<Calm> {
  bool _takesTaps = false;
  Timer? _moment;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  @override
  void didUpdateWidget(Calm old) {
    super.didUpdateWidget(old);
    if (widget.signal != null && old.signal != widget.signal) _begin();
  }

  @override
  void dispose() {
    _moment?.cancel();
    super.dispose();
  }

  void _begin() {
    _moment?.cancel();
    _takesTaps = false;
    // Counted from the first picture of them, however long a slow phone needs for that.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wait();
    });
  }

  void _wait() {
    _moment?.cancel();
    _moment = Timer(Motion.calm, () => setState(() => _takesTaps = true));
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _takesTaps ? null : (_) => _wait(),
    child: AbsorbPointer(absorbing: !_takesTaps, child: widget.child),
  );
}
