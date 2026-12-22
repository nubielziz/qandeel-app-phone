import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/common/quiet_toasts.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/orders/presentation/orders_accounts.dart';
import 'package:imei_hub/features/orders/presentation/orders_list.dart';
import 'package:imei_hub/features/orders/presentation/orders_rows.dart';
import 'package:imei_hub/features/orders/presentation/orders_visitor.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

/// The body of the Orders tab. Merchants and customers see the orders of their account, a visitor those this phone keeps.
class OrdersPage extends ConsumerWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => QuietToasts(only: NotificationCategory.order, child: _body(ref));

  Widget _body(WidgetRef ref) => switch (ref.watch(sessionControllerProvider)) {
    // Another account starts with an empty search.
    SignedIn(:final account) when account.scope.isMerchant => MerchantOrders(key: ValueKey(account.scope)),
    SignedIn() => const CustomerOrders(),
    SignedOut() || SignInPending() => const VisitorOrders(),
    SessionRestoring() => const OrdersScroll(slivers: [OrdersPart(child: OrderBones())]),
    SessionUnreachable(:final failure) => OrdersScroll(
      slivers: [
        OrdersPart(
          top: 6,
          child: FailureMessage(failure, onRetry: ref.read(sessionControllerProvider.notifier).restore),
        ),
      ],
    ),
  };
}
