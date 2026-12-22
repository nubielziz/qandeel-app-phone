import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';

/// A page or a part of one that could not be read, with a button to try again.
class FailureMessage extends StatelessWidget {
  const FailureMessage(this.failure, {required this.onRetry, super.key, this.card = true, this.actions = const []});

  final Object failure;
  final VoidCallback onRetry;
  final bool card;

  /// More buttons under "Try again".
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final failure = this.failure is Failure ? this.failure as Failure : const InvalidResponseFailure();
    final offline = failure is NetworkFailure;
    return StageMessage(
      icon: offline ? LucideIcons.wifiOff : LucideIcons.triangleAlert,
      title: offline ? 'You are offline' : 'This did not work',
      text: failureText(failure),
      reference: failureReference(failure),
      card: card,
      actions: [
        AppButton('Try again', kind: ButtonKind.stage, onTap: onRetry),
        ...actions,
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
  final VoidCallback onRetry;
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

/// Reads again what is on screen, for a pull or a button, and tells when that failed. The content stays in both cases.
Future<void> refreshOrTell(BuildContext context, Future<Failure?> Function() refresh) async {
  final notices = NoticeHost.of(context);
  final failure = await refresh();
  if (failure == null) return;
  notices.problem(failureText(failure));
  Haptics.refusal();
}

/// Loads the next page of a list before its end is on screen. It stands around the scroll view.
class LoadsMore extends StatelessWidget {
  const LoadsMore({required this.onMore, required this.child, super.key});

  /// About a screen before the end.
  static const _ahead = 900.0;

  final VoidCallback onMore;
  final Widget child;

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollUpdateNotification>(
    onNotification: (note) {
      if (note.metrics.axis == Axis.vertical && note.metrics.extentAfter < _ahead) onMore();
      return false;
    },
    child: child,
  );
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
            Text(
              failureText(failure),
              textAlign: TextAlign.center,
              style: AppType.small.copyWith(color: colors.inkSoft),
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
