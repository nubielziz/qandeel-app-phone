import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';

/// Reads again what failed. When it answers with a [Future], the button is busy until that is done.
typedef Retry = FutureOr<void> Function();

/// A page or a part of one that could not be read, with a button to try again.
class FailureMessage extends StatefulWidget {
  const FailureMessage(this.failure, {required this.onRetry, super.key, this.card = true, this.actions = const []});

  final Object failure;
  final Retry onRetry;
  final bool card;

  /// More buttons under "Try again".
  final List<Widget> actions;

  @override
  State<FailureMessage> createState() => _FailureMessageState();
}

class _FailureMessageState extends State<FailureMessage> {
  bool _busy = false;

  Future<void> _retry() async {
    final answer = widget.onRetry();
    if (answer is! Future<void>) return;
    setState(() => _busy = true);
    try {
      await answer;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final failure = switch (widget.failure) {
      final Failure failure => failure,
      _ => const InvalidResponseFailure(),
    };
    final offline = failure is NetworkFailure;
    return StageMessage(
      icon: offline ? LucideIcons.wifiOff : LucideIcons.triangleAlert,
      title: offline ? 'You are offline' : 'This did not work',
      text: failureText(failure),
      reference: failureReference(failure),
      card: widget.card,
      actions: [
        AppButton('Try again', kind: ButtonKind.stage, busy: _busy, onTap: _retry),
        ...widget.actions,
      ],
    );
  }
}

/// Shows an answer of the API: grey shapes while it is read, the content, or why there is none.
///
/// Content that is there stays: a refresh that fails is told by a notice ([refreshOrTell]).
class Loaded<T extends Object> extends StatelessWidget {
  const Loaded(
    this.value, {
    required this.waiting,
    required this.onRetry,
    required this.builder,
    super.key,
    this.failure,
  });

  final AsyncValue<T> value;

  /// The grey shapes, of the size of the content.
  final Widget waiting;
  final Retry onRetry;
  final Widget Function(T value) builder;

  /// In place of the message on a dark card, for a small part of a page.
  final Widget Function(Object failure)? failure;

  @override
  Widget build(BuildContext context) {
    final content = value.value;
    final error = content == null ? value.error : null;
    return LoadingSwap(
      ready: content != null || error != null,
      waiting: waiting,
      child: content != null
          ? builder(content)
          : error != null
          ? failure?.call(error) ?? FailureMessage(error, onRetry: onRetry)
          : const SizedBox.shrink(),
    );
  }
}

/// Nothing to show in a part of a page, or why that part could not be read. The rest of the page stays.
class PartMessage extends StatelessWidget {
  const PartMessage({required this.icon, required this.title, required this.text, super.key})
    : reference = null,
      onRetry = null;

  /// The part could not be read; [onRetry] reads it again.
  factory PartMessage.failure(Object error, {required String title, required VoidCallback onRetry}) {
    final failure = error is Failure ? error : const InvalidResponseFailure();
    return PartMessage._(
      icon: failure is NetworkFailure ? LucideIcons.wifiOff : LucideIcons.triangleAlert,
      title: title,
      text: failureText(failure),
      reference: failureReference(failure),
      onRetry: onRetry,
    );
  }

  const PartMessage._({
    required this.icon,
    required this.title,
    required this.text,
    required this.reference,
    required this.onRetry,
  });

  final LucideIcon icon;
  final String title;
  final String text;

  /// The small print for the support, when the shop gave one.
  final String? reference;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AppPage.side, 2, AppPage.side, 0),
    child: Surface(
      padding: EdgeInsets.fromLTRB(20, 22, 20, onRetry == null ? 22 : 8),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            // A phone with little room gives it to the words and the button.
            if (MediaQuery.sizeOf(context).height >= 700) ...[
              IconTile(icon, size: 44, iconSize: 21),
              const SizedBox(height: 12),
            ],
            Text(title, textAlign: TextAlign.center, style: AppType.bodyStrong),
            const SizedBox(height: 2),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppType.small.copyWith(color: context.colors.inkSoft),
            ),
            if (reference case final reference?) ...[
              const SizedBox(height: 4),
              Text(
                reference,
                textAlign: TextAlign.center,
                style: AppType.caption.copyWith(color: context.colors.inkFaint),
              ),
            ],
            if (onRetry case final onRetry?) LinkButton('Try again', onTap: onRetry),
          ],
        ),
      ),
    ),
  );
}

/// Reads again what is on screen, for a pull or a button, and tells when that failed. The content stays in both cases.
Future<void> refreshOrTell(BuildContext context, Future<Failure?> Function() refresh) async {
  final notices = NoticeHost.of(context);
  final failure = await refresh();
  if (failure == null) return;
  notices.problem(failureText(failure));
  Haptics.refusal();
}

/// Loads the next page of a list before its end is on screen. It stands around the scroll view.
class LoadsMore extends StatefulWidget {
  const LoadsMore({required this.onMore, required this.child, super.key});

  final VoidCallback onMore;
  final Widget child;

  @override
  State<LoadsMore> createState() => _LoadsMoreState();
}

class _LoadsMoreState extends State<LoadsMore> {
  /// About a screen before the end.
  static const _ahead = 900.0;

  /// More than what stands at the end of a list ([ListEnd]) grows by when it changes.
  static const _newRows = 200.0;

  /// Where the end was when more was asked for. The same end asks once: else every move of the finger would send a request again
  /// that has just failed.
  double? _asked;

  bool _onScroll(ScrollUpdateNotification note) {
    final ScrollMetrics(:axis, :extentAfter, maxScrollExtent: end) = note.metrics;
    if (axis != Axis.vertical) return false;
    if (extentAfter >= _ahead) {
      _asked = null;
    } else if (_asked == null || (end - _asked!).abs() > _newRows) {
      _asked = end;
      widget.onMore();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollUpdateNotification>(onNotification: _onScroll, child: widget.child);
}

/// The end of a list that loads by page: a ring while the next page comes, or a way to try again.
class ListEnd extends StatelessWidget {
  const ListEnd(this.list, {required this.onMore, super.key});

  final PagedState<Object?> list;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (list.loadMoreFailure case final failure?) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                failureText(failure),
                textAlign: TextAlign.center,
                style: AppType.small.copyWith(color: colors.inkSoft),
              ),
            ),
            LinkButton('Try again', onTap: onMore),
          ],
        ),
      );
    }
    if (!list.hasMore) return const SizedBox.shrink();
    return SizedBox(
      height: 64,
      child: Center(
        child: list.isLoadingMore
            ? Semantics(
                label: 'Loading more',
                child: OrbitSpinner(color: colors.accentInk),
              )
            // A list shorter than the screen never scrolls: then a tap asks for more.
            : LinkButton('Show more', onTap: onMore),
      ),
    );
  }
}
