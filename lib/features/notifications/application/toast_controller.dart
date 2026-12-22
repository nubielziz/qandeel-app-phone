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
  int _held = 0;
  NotificationItem? _last;
  bool _screenOpen = false;

  @override
  NotificationToast? build() {
    ref.watch(accountScopeOrNullProvider);
    _timer = null;
    _screenOpen = false;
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

  /// The notifications are on screen, which shows new items itself. Call [screenClosed] when it goes away.
  void screenOpened() {
    _screenOpen = true;
    _forget();
  }

  void screenClosed() => _screenOpen = false;

  void _forget() {
    _held = 0;
    _last = null;
  }

  void _onEvent(NotificationEvent event) {
    if (event is! NotificationArrived || !event.isLive || isOver(ref)) return;
    if (_screenOpen || !ref.read(appActiveProvider)) return;
    if (_timer == null) {
      _show(_toastOf(event.item));
    } else {
      _held++;
      _last = event.item;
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
    final last = _last;
    if (last == null) return;
    _show(_held == 1 ? _toastOf(last) : SummaryToast(_held));
    _forget();
  }

  NotificationToast _toastOf(NotificationItem item) =>
      ItemToast(title: item.title, text: toastText(item.body), link: item.link);
}

final notificationToastProvider = NotifierProvider<NotificationToastController, NotificationToast?>(
  NotificationToastController.new,
);
