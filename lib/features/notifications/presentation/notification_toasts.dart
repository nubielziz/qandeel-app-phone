import 'package:flutter/widgets.dart' hide LockState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/app_lock.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/notifications/application/toast_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_toast.dart';

/// Tells over every page what has just arrived, with a way to it. It stands inside [Go] and [NoticeHost], around all pages, and
/// keeps the live stream of the account open.
class NotificationToasts extends ConsumerWidget {
  const NotificationToasts({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Behind the fingerprint nobody may read what happens in the account.
    final open = ref.watch(appLockProvider) == LockState.open;
    ref.listen(notificationToastProvider, (_, toast) {
      if (toast == null || !open) return;
      final (words, link) = switch (toast) {
        // In large letters both would fill a small screen.
        ItemToast(:final title, :final text, :final link) => (
          text.isEmpty || context.largeText ? title : '$title\n$text',
          link,
        ),
        SummaryToast(:final count) => ('$count new notifications', null),
      };
      final destination = ref.read(appLinksProvider).fromPath(link) ?? const AppDestination.notifications();
      NoticeHost.of(context).done(words, action: (label: 'View', onTap: () => Go.of(context).to(destination)));
    });
    return child;
  }
}
