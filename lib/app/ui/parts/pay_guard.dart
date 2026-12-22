import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';

/// Around a button that pays: takes no tap that was meant for what stood there before, such as the second one of a double tap on
/// "Continue to payment".
///
/// Money leaves only once the button has stood in its place, with its amount, for the time of [quiet] without a tap. Until then it
/// looks as always. The check stands in the action itself, so it also holds for a keyboard and a screen reader.
class PayGuard extends StatefulWidget {
  const PayGuard({required this.amount, required this.onPay, required this.builder, super.key});

  static const quiet = Motion.calm;

  /// What would be paid, or null while the button does not say it. Another amount has to be seen first too.
  final String? amount;

  /// Null while nothing can be paid.
  final VoidCallback? onPay;

  /// Gives the guarded action to the button.
  final Widget Function(VoidCallback? onTap) builder;

  @override
  State<PayGuard> createState() => _PayGuardState();
}

class _PayGuardState extends State<PayGuard> {
  Animation<double>? _entrance;
  bool _inPlace = false;

  /// The amount on the button while it stands in its place.
  String? _seen;

  /// Runs while a tap is too early.
  Timer? _quiet;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route?.animation != _entrance) {
      _entrance?.removeStatusListener(_moved);
      _entrance = route?.animation?..addStatusListener(_moved);
    }
    _inPlace = PayGuardPlace._reachedAt(context) && (route?.isCurrent ?? true);
    _look();
  }

  @override
  void didUpdateWidget(PayGuard old) {
    super.didUpdateWidget(old);
    _look();
  }

  @override
  void dispose() {
    _entrance?.removeStatusListener(_moved);
    _quiet?.cancel();
    super.dispose();
  }

  void _moved(AnimationStatus _) => _look();

  void _look() {
    final seen = _inPlace && (_entrance?.isCompleted ?? true) ? widget.amount : null;
    if (seen == _seen) return;
    _seen = seen;
    _wait();
  }

  void _wait() {
    _quiet?.cancel();
    _quiet = Timer(PayGuard.quiet, () {});
  }

  void _tap() {
    // A quick series of taps stays one, however long it is.
    if (_quiet?.isActive ?? false) return _wait();
    if (_seen != null) widget.onPay?.call();
  }

  @override
  Widget build(BuildContext context) => widget.builder(widget.onPay == null ? null : _tap);
}

/// Around a step that slides in: tells the [PayGuard] in it when the step has reached its place. A page that opens needs none.
class PayGuardPlace extends InheritedWidget {
  const PayGuardPlace({required this.reached, required super.child, super.key});

  final bool reached;

  static bool _reachedAt(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PayGuardPlace>()?.reached ?? true;

  @override
  bool updateShouldNotify(PayGuardPlace old) => old.reached != reached;
}
