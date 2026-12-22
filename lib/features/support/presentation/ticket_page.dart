import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/ticket_links.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/presentation/ticket_bar.dart';
import 'package:imei_hub/features/support/presentation/ticket_messages.dart';
import 'package:imei_hub/features/support/presentation/ticket_reply.dart';

/// One conversation with support, which goes on while it is open.
class TicketPage extends ConsumerStatefulWidget {
  /// A merchant's ticket, by its id in the portal.
  const TicketPage.account(int this._id, {super.key}) : _token = null;

  /// The ticket of a visitor or a customer, by the token of its link. The token opens the whole conversation: it is never shown.
  const TicketPage.guest(String this._token, {super.key}) : _id = null;

  final int? _id;
  final String? _token;

  @override
  ConsumerState<TicketPage> createState() => _TicketPageState();
}

class _TicketPageState extends ConsumerState<TicketPage> {
  late final TicketAccess _access = switch (widget._token) {
    final token? => TicketByToken(token),
    null => TicketById(widget._id!),
  };

  /// "Try again" was tapped and has no answer yet.
  bool _retrying = false;

  /// The controller of the last visit is being let go: see [_openAgain].
  bool _leaving = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    await ref.read(conversationProvider(_access).notifier).refresh();
    if (mounted) setState(() => _retrying = false);
  }

  /// A conversation that was put away stays so for as long as its controller lives. It goes once this page stops watching it, and
  /// the ticket then opens for whoever is here now.
  Future<void> _openAgain() async {
    setState(() => _leaving = true);
    for (var frame = 0; frame < 10 && mounted && ref.read(conversationProvider(_access).exists); frame++) {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted) setState(() => _leaving = false);
  }

  @override
  Widget build(BuildContext context) {
    // Null while there is a conversation, whose parts watch it themselves: a letter in the reply box does not build the page.
    final state = _leaving
        ? const ConversationLoading()
        : ref.watch(conversationProvider(_access).select((state) => state is ConversationReady ? null : state));
    final waits = _retrying || state is ConversationLoading;
    // Outside the LayoutBuilder, whose builder runs with every frame of the keyboard.
    final content = LoadingSwap(
      ready: !waits,
      waiting: const _Bones(),
      child: state == null
          ? TicketMessages(_access)
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppPage.side),
              child: _Instead(state, access: _access, onRetry: _retry, onOpenAgain: _openAgain),
            ),
    );
    return AppPage(
      bar: _leaving
          // The bar reads the conversation too, so only its room stays for these few frames.
          ? ColoredBox(
              color: context.colors.over,
              child: SizedBox(height: MediaQuery.paddingOf(context).top + TicketBar.height, width: double.infinity),
            )
          : TicketBar(_access),
      // The reply is not the bottom of the frame, which does not know how much room the bar above leaves: large text makes it
      // higher.
      child: LayoutBuilder(
        builder: (context, room) => Column(
          children: [
            Expanded(
              child: MediaQuery.removePadding(context: context, removeBottom: state == null, child: content),
            ),
            if (state == null) NoticeFloor(onKeyboard: true, child: TicketReplyBar(_access, room: room.maxHeight)),
          ],
        ),
      ),
    );
  }
}

/// Why there is no conversation, and what to do now.
class _Instead extends ConsumerWidget {
  const _Instead(this.state, {required this.access, required this.onRetry, required this.onOpenAgain});

  final ConversationState state;
  final TicketAccess access;
  final VoidCallback onRetry;
  final VoidCallback onOpenAgain;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // There is nothing to come back to here, except after a sign-in.
    AppButton leadTo(String label, AppDestination destination) => AppButton(
      label,
      kind: ButtonKind.stage,
      onTap: () => Go.of(context).to(destination, replace: destination is! SignInDestination),
    );
    final signedIn = ref.watch(accountScopeOrNullProvider) != null;
    return switch (state) {
      ConversationFailed(failure: ApiFailure(status: 401)) => StageMessage(
        icon: LucideIcons.lockKeyhole,
        title: 'Sign in to read this ticket',
        text: 'It opens here as soon as you are signed in.',
        actions: [leadTo('Sign in', const AppDestination.signIn())],
      ),
      ConversationFailed(failure: ApiFailure(status: 403) && final failure) => StageMessage(
        icon: LucideIcons.lockKeyhole,
        title: 'You cannot open this ticket',
        text: failureText(failure),
        reference: failureReference(failure),
        actions: [leadTo('Back to support', const AppDestination.tickets())],
      ),
      ConversationFailed(:final failure) => FailureMessage(failure, onRetry: onRetry),
      ConversationEnded() => StageMessage(
        icon: LucideIcons.searchX,
        title: 'We could not find this ticket',
        text: switch (access) {
          TicketByToken() => 'The link may be incomplete or no longer valid. Open the link from your ticket email again, or send a new ticket.',
          TicketById() => 'It may belong to another account, or the link is incomplete.',
        },
        actions: [
          switch (access) {
            TicketByToken() => leadTo('Send a new ticket', newTicketDestination(signedIn: signedIn, orderId: null)),
            TicketById() => leadTo('Back to support', const AppDestination.tickets()),
          },
        ],
      ),
      ConversationClosed() => StageMessage(
        icon: LucideIcons.userRound,
        title: 'The account changed',
        text: 'You signed in or out while this ticket was open, so it was put away.',
        actions: [AppButton('Open it again', kind: ButtonKind.stage, onTap: onOpenAgain)],
      ),
      ConversationLoading() || ConversationReady() => const SizedBox.shrink(),
    };
  }
}

/// The shapes of a conversation that is still to come.
class _Bones extends StatelessWidget {
  const _Bones();

  @override
  Widget build(BuildContext context) => const SingleChildScrollView(
    physics: NeverScrollableScrollPhysics(),
    padding: EdgeInsets.fromLTRB(AppPage.side, 14, AppPage.side, 18),
    child: Breathing(
      label: 'Loading the ticket',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          Bone(height: 64, radius: 18),
          _BubbleBone(height: 88, width: 300, mine: true),
          _BubbleBone(height: 88, width: 280),
          _BubbleBone(height: 110, width: 280),
          _BubbleBone(height: 44, width: 236, mine: true),
        ],
      ),
    ),
  );
}

class _BubbleBone extends StatelessWidget {
  const _BubbleBone({required this.height, required this.width, this.mine = false});

  final double height;
  final double width;
  final bool mine;

  @override
  Widget build(BuildContext context) => Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: Padding(
      padding: EdgeInsets.only(left: mine ? 0 : 38),
      child: Bone(height: height, width: width, radius: 18),
    ),
  );
}
