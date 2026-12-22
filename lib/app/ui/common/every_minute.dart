import 'dart:async';

import 'package:flutter/widgets.dart';

/// Builds again every minute, for what says how long ago something was.
class EveryMinute extends StatefulWidget {
  const EveryMinute({required this.builder, super.key});

  final WidgetBuilder builder;

  @override
  State<EveryMinute> createState() => _EveryMinuteState();
}

class _EveryMinuteState extends State<EveryMinute> {
  late final Timer _minute;

  @override
  void initState() {
    super.initState();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _minute.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
