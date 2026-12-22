import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/features/notifications/application/toast_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';

/// Holds back the toasts of what [child] tells by itself, while it is the page on top and, in a tab, while its tab is open.
class QuietToasts extends ConsumerStatefulWidget {
  const QuietToasts({required this.child, super.key, this.only});

  /// The one category the page shows; null where it shows every notification.
  final NotificationCategory? only;
  final Widget child;

  @override
  ConsumerState<QuietToasts> createState() => _QuietToastsState();
}

class _QuietToastsState extends ConsumerState<QuietToasts> {
  late final NotificationToastController _toasts = ref.read(notificationToastProvider.notifier);
  bool _quiet = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A tab that is not the open one has its tickers off.
    final quiet = (ModalRoute.isCurrentOf(context) ?? true) && TickerMode.valuesOf(context).enabled;
    if (quiet == _quiet) return;
    _quiet = quiet;
    quiet ? _toasts.screenOpened(widget.only) : _toasts.screenClosed(widget.only);
  }

  @override
  void dispose() {
    if (_quiet) _toasts.screenClosed(widget.only);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
