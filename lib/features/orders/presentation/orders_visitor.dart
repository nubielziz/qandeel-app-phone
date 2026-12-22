import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/orders/presentation/orders_list.dart';
import 'package:imei_hub/features/orders/presentation/orders_rows.dart';
import 'package:imei_hub/features/orders/presentation/orders_time.dart';

/// The orders a visitor placed or opened on this phone. Each is read on its own, by the token that opens it.
class VisitorOrders extends ConsumerWidget {
  const VisitorOrders({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kept = ref.watch(guestOrderListProvider);
    final now = ref.watch(clockProvider)();
    final found = <(AccessToken, TrackedOrder)>[];
    final failed = <(AccessToken, Object)>[];
    var waiting = false;
    for (final saved in kept.value ?? const <AccessToken>[]) {
      switch (ref.watch(trackedOrderProvider(saved.token))) {
        case AsyncValue(value: final order?):
          found.add((saved, order));
        case AsyncValue(:final error?):
          failed.add((saved, error));
        case AsyncValue(isLoading: true):
          waiting = true;
        // The shop has no such order any more, and the phone forgets it.
        default:
      }
    }
    found.sort((one, other) => other.$2.placedAt.compareTo(one.$2.placedAt));

    /// Reads all of [orders] again and answers the first failure.
    Future<Failure?> refresh(Iterable<AccessToken> orders) async {
      final answers = await Future.wait([
        for (final saved in orders) ref.read(trackedOrderProvider(saved.token).notifier).refresh(),
      ]);
      return answers.nonNulls.firstOrNull;
    }

    void retryAll() {
      ref.invalidate(guestOrderListProvider);
      for (final (saved, _) in failed) {
        ref.invalidate(trackedOrderProvider(saved.token));
      }
    }

    final failure = kept.value == null ? kept.error : failed.firstOrNull?.$2;
    final reading = kept.value == null && failure == null || waiting;
    return OrdersScroll(
      onRefresh: () => refresh(kept.value ?? const []),
      slivers: [
        if (found.isNotEmpty) ...[
          OrderGroups([for (final (saved, order) in found) _entryOf(context, saved, order, now)]),
          if (failed.isNotEmpty)
            OrdersPart(
              top: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('Not loaded'),
                  RowGroup(
                    children: [
                      for (final (saved, error) in failed)
                        _NotLoaded(
                          key: ValueKey(saved.token.hashCode),
                          title: saved.label,
                          failure: error is Failure ? error : const InvalidResponseFailure(),
                          onRetry: () => refreshOrTell(context, () => refresh([saved])),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ] else
          OrdersInstead(
            reading
                ? const AsyncLoading()
                : failure == null
                ? const AsyncData(true)
                : AsyncError(failure, StackTrace.empty),
            onRetry: retryAll,
            child: const NoOrders(),
          ),
        if (!reading || found.isNotEmpty) const OrdersPart(top: 16, child: _SignIn()),
      ],
    );
  }

  static OrderEntry _entryOf(BuildContext context, AccessToken saved, TrackedOrder order, DateTime now) => OrderEntry(
    id: saved.token.hashCode,
    status: order.status,
    service: order.serviceName,
    type: order.serviceType,
    time: orderTime(order.placedAt, now: now),
    delivery: _delivery(order.deliveryTime.trim()),
    onTap: () => Go.of(context).to(AppDestination.order(saved.token)),
  );

  /// The time comes from staff, so it is not always a number.
  static String? _delivery(String time) => switch (time) {
    '' => null,
    _ when time.startsWith(RegExp(r'\d')) => 'Delivered within $time',
    _ => 'Delivery time: $time',
  };
}

/// An order that could not be read. A tap reads it again, and shows that until the answer is there.
class _NotLoaded extends StatefulWidget {
  const _NotLoaded({required this.title, required this.failure, required this.onRetry, super.key});

  final String title;
  final Failure failure;
  final Future<void> Function() onRetry;

  @override
  State<_NotLoaded> createState() => _NotLoadedState();
}

class _NotLoadedState extends State<_NotLoaded> {
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    await widget.onRetry();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => LinkRow(
    icon: LucideIcons.refreshCw,
    leading: _busy
        ? SizedBox.square(
            dimension: 36,
            child: Center(
              child: Semantics(
                label: 'Loading',
                child: OrbitSpinner(color: context.colors.accentInk),
              ),
            ),
          )
        : null,
    title: widget.title,
    note: failureText(widget.failure),
    onTap: _busy ? null : _retry,
  );
}

/// The way from the orders of this phone to those of an account.
class _SignIn extends StatelessWidget {
  const _SignIn();

  @override
  Widget build(BuildContext context) => RowGroup(
    children: [
      LinkRow(
        icon: LucideIcons.logIn,
        title: 'Sign in',
        note: 'See the orders of your account.',
        onTap: () => Go.of(context).to(const AppDestination.signIn()),
      ),
    ],
  );
}
