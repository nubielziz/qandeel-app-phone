import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';

/// The mark of a notification: what happened says more than its category, where the API names it.
(LucideIcon, Tone?) notificationMark(NotificationItem item) => switch (item.event) {
  'order.completed' => (LucideIcons.circleCheck, Tone.success),
  'order.failed' => (LucideIcons.rotateCcw, Tone.danger),
  'deposit.approved' => (LucideIcons.arrowDownLeft, Tone.success),
  'invoice.paid' => (LucideIcons.receipt, Tone.success),
  'wallet.low_balance' => (LucideIcons.wallet, Tone.warning),
  _ => switch (item.category) {
    NotificationCategory.announcement => (LucideIcons.megaphone, null),
    NotificationCategory.marketing => (LucideIcons.badgeDollarSign, null),
    NotificationCategory.order => (LucideIcons.clipboardList, null),
    NotificationCategory.payment => (LucideIcons.creditCard, null),
    NotificationCategory.wallet => (LucideIcons.wallet, null),
    NotificationCategory.billing => (LucideIcons.receipt, null),
    NotificationCategory.support => (LucideIcons.headset, null),
    NotificationCategory.account => (LucideIcons.userRound, null),
    NotificationCategory.alert => (LucideIcons.triangleAlert, Tone.warning),
    NotificationCategory.price => (LucideIcons.tag, Tone.accent),
    NotificationCategory.unknown => (LucideIcons.bell, null),
  },
};
