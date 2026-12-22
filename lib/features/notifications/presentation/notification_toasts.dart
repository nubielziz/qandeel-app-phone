import 'package:flutter/widgets.dart' hide LockState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/amounts.dart' as amounts;
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/notifications/application/toast_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_toast.dart';
import 'package:imei_hub/features/notifications/presentation/notification_mark.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// Tells over every page what has just arrived, with a way to it. It stands inside [Go] and [NoticeHost], around all pages, and
/// keeps the live stream of the account open.
class NotificationToasts extends ConsumerStatefulWidget {
  const NotificationToasts({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<NotificationToasts> createState() => _NotificationToastsState();
}

class _NotificationToastsState extends ConsumerState<NotificationToasts> {
  VoidCallback? _takeAway;

  @override
  Widget build(BuildContext context) {
    // What it says belongs to the account that has just left.
    ref.listen(accountScopeOrNullProvider, (_, _) => _takeAway?.call());
    // Behind the fingerprint nobody may read what happens in the account.
    final open = ref.watch(appLockProvider) == LockState.open;
    final hidesBalance = amounts.hidesBalance(ref);
    ref.listen(notificationToastProvider, (_, toast) {
      if (toast == null || !open) return;
      final (words, icon, link) = switch (toast) {
        ItemToast(:final item, :final title, :final text, :final link) => (
          // In large letters both would fill a small screen.
          text.isEmpty || context.largeText || (item.namesBalance && hidesBalance) ? title : '$title\n$text',
          notificationMark(item).$1,
          link,
        ),
        SummaryToast(:final count) => ('$count new notifications', LucideIcons.bell, null),
      };
      final destination = ref.read(appLinksProvider).fromPath(link) ?? const AppDestination.notifications();
      _takeAway = NoticeHost.of(context)
          .news(words, icon: icon, action: (label: 'View', onTap: () => Go.of(context).to(destination)));
    });
    return widget.child;
  }
}
