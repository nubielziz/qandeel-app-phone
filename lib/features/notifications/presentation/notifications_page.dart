import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/new_row.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/toast_controller.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/notifications/domain/price_change.dart';
import 'package:imei_hub/features/notifications/domain/unread_count.dart';
import 'package:imei_hub/features/notifications/presentation/notifications_row.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

void _tellProblem(NoticeHostState notices, Failure failure) {
  notices.problem(failureText(failure));
  Haptics.refusal();
}

/// The inbox of the account, by day. It follows what happens while it is open, so no toast repeats it meanwhile.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  late final NotificationToastController _toasts = ref.read(notificationToastProvider.notifier);
  NotificationView _view = NotificationView.all;

  /// The lists that were opened: the one out of sight stays as it is until the page closes.
  final Set<NotificationView> _opened = {NotificationView.all};

  /// The newest notification among the rows on screen: one that waits above them was not seen yet.
  int _newestShown = 0;
  bool _onTop = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop == _onTop) return;
    _onTop = onTop;
    onTop ? _toasts.screenOpened() : _toasts.screenClosed();
  }

  @override
  void dispose() {
    if (_onTop) _toasts.screenClosed();
    super.dispose();
  }

  void _tell(ActionState<int> state) {
    final notices = NoticeHost.of(context);
    switch (state) {
      case ActionDone(:final value):
        notices.done(value > 0 ? '${formatNumber(value)} marked as read' : 'Everything was already read');
      case ActionFailed(:final failure):
        _tellProblem(notices, failure);
      case ActionIdle() || ActionRunning():
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(markAllReadProvider, (_, state) => _tell(state));
    for (final view in _opened) {
      ref.listen(notificationListProvider(view), (_, _) {});
    }
    final unread = ref.watch(unreadCountProvider) ?? 0;
    return AppPage(
      bar: TopBar(
        'Notifications',
        actions: [
          _markAll(context, unread),
          if (ref.watch(accountProvider.select((account) => account?.canSetNotificationPreferences ?? false)))
            AppIconButton(
              LucideIcons.settings,
              label: 'Notification settings',
              onTap: () => Go.of(context).to(const AppDestination.notificationPreferences()),
            ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 0),
            child: ConnectedButtons(
              label: 'Show notifications',
              value: _view,
              onChanged: (view) => setState(() {
                _view = view;
                _opened.add(view);
              }),
              choices: [
                const Choice(NotificationView.all, 'All'),
                Choice(
                  NotificationView.unread,
                  // The API stops counting at a hundred, and that is no number to show.
                  unread > 99 ? 'Unread ${unreadBadge(unread)}' : 'Unread',
                  count: unread > 99 ? null : unread,
                ),
              ],
            ),
          ),
          Expanded(
            child: _Inbox(_view, key: ValueKey(_view), onShown: (newest) => _newestShown = newest),
          ),
        ],
      ),
    );
  }

  /// Marks what is on screen, so that what arrives meanwhile stays unread.
  Widget _markAll(BuildContext context, int unread) {
    final items = ref.watch(notificationListProvider(_view)).value?.items ?? const [];
    final possible =
        items.isNotEmpty &&
        (unread > 0 || items.any((item) => item.isUnread)) &&
        !ref.watch(markAllReadProvider).isRunning;
    return AppIconButton(
      LucideIcons.checkCheck,
      label: 'Mark all as read',
      size: 23,
      color: possible ? context.colors.accentInk : context.colors.inkFaint,
      onTap: possible
          ? () => ref.read(markAllReadProvider.notifier).markAll([
              for (final item in items)
                if (item.id <= _newestShown) item,
            ])
          : null,
    );
  }
}

/// One of the two lists, with each of its states.
class _Inbox extends ConsumerStatefulWidget {
  const _Inbox(this.view, {required this.onShown, super.key});

  final NotificationView view;

  /// Tells the id of the newest row each time it can be another one; 0 for none.
  final ValueChanged<int> onShown;

  @override
  ConsumerState<_Inbox> createState() => _InboxState();
}

class _InboxState extends ConsumerState<_Inbox> {
  /// Half the distance between two cards: their shadows lie in it, where the sliding room of a new row does not cut them off.
  static const _gap = 5.0;
  static const _sides = EdgeInsets.symmetric(horizontal: AppPage.side);
  static const _top = 16.0;

  late final _scroll = ScrollController()..addListener(_onScroll);

  /// The newest notification among the rows; null until the first page is there, of which nothing is new.
  int? _newest;

  /// The rows that came since then. Each one slides in when it is first built.
  final Set<int> _arrived = {};

  NotificationListController get _list => ref.read(notificationListProvider(widget.view).notifier);

  @override
  void initState() {
    super.initState();
    _takeIn(ref.read(notificationListProvider(widget.view)).value);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _atTop => !_scroll.hasClients || _scroll.offset <= 0;

  void _onScroll() {
    final list = ref.read(notificationListProvider(widget.view)).value;
    if (_atTop && list != null && newestIdOf(list.items) > (_newest ?? 0)) setState(() => _takeIn(list));
  }

  /// Whoever reads the top of the list sees a new row slide in. Further down it would push away what is being read, so it waits
  /// until the person is back at the top.
  void _takeIn(PagedState<NotificationItem>? list) {
    final before = _newest;
    if (list == null) {
      _newest = null;
    } else if (before == null) {
      _newest = newestIdOf(list.items);
    } else if (_atTop) {
      final arrived = [
        for (final item in list.items)
          if (item.id > before) item,
      ];
      if (arrived.isEmpty) return;
      _arrived.addAll(arrived.map((item) => item.id));
      _newest = newestIdOf(arrived);
      _readOut(arrived);
    }
    widget.onShown(_newest ?? 0);
  }

  /// No toast tells a screen reader of what arrives on this page.
  void _readOut(List<NotificationItem> arrived) => SemanticsService.sendAnnouncement(
    View.of(context),
    arrived.length == 1
        ? 'New notification: ${arrived.single.title}'
        : '${formatNumber(arrived.length)} new notifications',
    Directionality.of(context),
  );

  /// The number of unread ones stands over the list and is asked for apart from it.
  Future<Failure?> _readAgain() {
    unawaited(ref.read(unreadCountProvider.notifier).refresh());
    return _list.refresh();
  }

  Future<void> _markRead(NotificationItem item) async {
    final notices = NoticeHost.of(context);
    final failure = await ref.read(notificationReaderProvider).markRead(item);
    if (failure != null) _tellProblem(notices, failure);
  }

  VoidCallback? _follow(NotificationItem item, String? link) => switch (ref.read(appLinksProvider).fromPath(link)) {
    // The person is already here.
    null || NotificationsDestination() => null,
    final destination => () {
      ref.read(notificationReaderProvider).opened(item);
      Go.of(context).to(destination);
    },
  };

  /// A notice about one price leads to its service from the whole card.
  VoidCallback? _tapOf(NotificationItem item) =>
      (item.prices.length == 1 ? _follow(item, item.prices.single.link) : null) ??
      _follow(item, item.link) ??
      (item.isUnread ? () => _markRead(item) : null);

  VoidCallback? _priceTapOf(NotificationItem item, PriceLine line) =>
      item.prices.length == 1 ? null : _follow(item, line.link);

  @override
  Widget build(BuildContext context) {
    ref.listen(notificationListProvider(widget.view), (_, list) => _takeIn(list.value));
    return Loaded(
      ref.watch(notificationListProvider(widget.view)),
      waiting: const SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(AppPage.side, _top, AppPage.side, 0),
        child: NotificationBones(),
      ),
      onRetry: _readAgain,
      failure: (failure) => SingleChildScrollView(
        padding: _endOf(context).add(const EdgeInsets.fromLTRB(AppPage.side, _top, AppPage.side, 0)),
        child: FailureMessage(failure, onRetry: _readAgain),
      ),
      builder: (list) => PullToRefresh(
        onRefresh: () => refreshOrTell(context, _readAgain),
        child: list.isEmpty && !list.hasMore ? _empty(context) : _rows(context, list),
      ),
    );
  }

  static EdgeInsets _endOf(BuildContext context) => EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16);

  Widget _empty(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: _endOf(context).add(const EdgeInsets.fromLTRB(AppPage.side, _top, AppPage.side, 0)),
    children: [
      switch (widget.view) {
        NotificationView.all => const StageMessage(
          icon: LucideIcons.bell,
          title: 'No notifications yet',
          text: 'When something happens, like the result of an order, you will see it here.',
        ),
        NotificationView.unread => const _CaughtUp(),
      },
    ],
  );

  Widget _rows(BuildContext context, PagedState<NotificationItem> list) {
    final items = [
      for (final item in list.items)
        if (item.id <= (_newest ?? item.id)) item,
    ];
    final now = ref.read(clockProvider)();
    String? titleOf(int index) => index == items.length
        ? null
        : dayTitle(items[index].createdAt, above: index == 0 ? null : items[index - 1].createdAt, now: now);
    return LoadsMore(
      // After a failure the person asks again at the end of the list, not every move of the finger.
      onMore: list.loadMoreFailure == null ? _list.loadMore : () {},
      child: Arrivals(
        count: items.length,
        child: NotificationListener<ScrollMetricsNotification>(
          // A list that got shorter can be back at its top without having been scrolled.
          onNotification: (_) {
            _onScroll();
            return false;
          },
          child: ListView.builder(
            key: PageStorageKey(widget.view),
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: _endOf(context).add(const EdgeInsets.only(top: _top - _gap)),
            itemCount: items.length + 1,
            findChildIndexCallback: (key) => switch (items.indexWhere((item) => ValueKey(item.id) == key)) {
              -1 => null,
              final index => index,
            },
            itemBuilder: (context, index) {
              if (index == items.length) return ListEnd(list, onMore: _list.loadMore);
              final item = items[index];
              final day = titleOf(index);
              return Column(
                key: ValueKey(item.id),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (day != null) Padding(padding: _sides, child: SectionTitle(day, quiet: true)),
                  NewRow(
                    isNew: _arrived.remove(item.id),
                    child: Arrival(
                      index: index,
                      child: Padding(
                        // The title of a day brings its own room.
                        padding: _sides.add(
                          EdgeInsets.only(top: day == null ? _gap : 0, bottom: titleOf(index + 1) == null ? _gap : 0),
                        ),
                        child: NotificationRow(item, onTap: _tapOf(item), onPrice: (line) => _priceTapOf(item, line)),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The unread list with nothing in it, which is good news and needs no picture.
class _CaughtUp extends StatelessWidget {
  const _CaughtUp();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 90, horizontal: 14),
    child: Column(
      children: [
        Semantics(
          header: true,
          child: const Text('You are all caught up', textAlign: TextAlign.center, style: AppType.heading),
        ),
        const SizedBox(height: 6),
        Text(
          'You have no unread notifications.',
          textAlign: TextAlign.center,
          style: AppType.body.copyWith(color: context.colors.inkSoft),
        ),
      ],
    ),
  );
}
