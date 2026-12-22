import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_toast.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The toast to show now. Listen to it: every state that is not null is shown once.
///
/// A live item toasts at once and opens a window of three seconds. What arrives within it is held and shown at its end, as
/// the item itself or as one "how many", which opens the next window.
final class NotificationToastController extends Notifier<NotificationToast?> with BuildLife<NotificationToast?> {
  static const _window = Duration(seconds: 3);

  Timer? _timer;
  final _held = <NotificationItem>[];

  /// One entry per screen that is open and tells news by itself: the category it shows, or null for all of them.
  final _open = <NotificationCategory?>[];

  @override
  NotificationToast? build() {
    ref.watch(accountScopeOrNullProvider);
    _timer = null;
    _forget();
    // The feed closes when its account is gone, also while nobody listens here and this is not built again yet.
    final events = ref.watch(notificationFeedProvider).events.listen(_onEvent, onDone: _forget);
    ref.listen(appActiveProvider, (_, active) {
      if (!active) _forget();
    });
    ref.onDispose(() {
      _timer?.cancel();
      unawaited(events.cancel());
    });
    return null;
  }

  /// Two equal toasts after each other are two toasts.
  @override
  bool updateShouldNotify(NotificationToast? previous, NotificationToast? next) => true;

  /// A screen is open that tells new items by itself: all of them, or those of the category [only]. Call [screenClosed] with
  /// the same when it goes away.
  void screenOpened([NotificationCategory? only]) {
    _open.add(only);
    _held.removeWhere((item) => _isShown(item.category));
  }

  void screenClosed([NotificationCategory? only]) => _open.remove(only);

  bool _isShown(NotificationCategory category) => _open.contains(null) || _open.contains(category);

  void _forget() => _held.clear();

  void _onEvent(NotificationEvent event) {
    if (event is! NotificationArrived || !event.isLive || isOver(ref)) return;
    if (_isShown(event.item.category) || !ref.read(appActiveProvider)) return;
    if (_timer == null) {
      _show(ItemToast(event.item));
    } else {
      _held.add(event.item);
    }
  }

  void _show(NotificationToast toast) {
    state = toast;
    final ref = this.ref;
    _timer = Timer(_window, () {
      if (!isOver(ref)) _endWindow();
    });
  }

  void _endWindow() {
    _timer = null;
    if (_held.isEmpty) return;
    _show(_held.length == 1 ? ItemToast(_held.single) : SummaryToast(_held.length));
    _forget();
  }
}

final notificationToastProvider = NotifierProvider<NotificationToastController, NotificationToast?>(
  NotificationToastController.new,
);
