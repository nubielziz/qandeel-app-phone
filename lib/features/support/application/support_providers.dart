import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/time/refresh_scheduler.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/support/data/api_support_repository.dart';
import 'package:imei_hub/features/support/data/ticket_event_parser.dart';
import 'package:imei_hub/features/support/domain/support_repository.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_event.dart';
import 'package:imei_hub/features/support/domain/unread_tickets.dart';

final supportRepositoryProvider = Provider<SupportRepository>(
  (ref) => ApiSupportRepository(ref.watch(apiClientProvider)),
);

extension TicketEvents on Ref {
  /// Calls [refresh] when the account's live stream says that a ticket changed or that events may have been missed. A burst
  /// gives one call. Call it in `build`.
  void refreshOnTicketChanges(void Function() refresh) {
    final connection = watch(accountStreamProvider);
    if (connection == null) return;
    final scheduler = RefreshScheduler(refresh);
    onDispose(scheduler.dispose);
    listenToTickets(
      connection,
      onEvent: (event) {
        if (changesTicketList(event)) scheduler.request();
      },
      onReadAgain: scheduler.request,
    );
  }

  /// Hears what [connection] says about tickets, and when events may have been missed: also at every return to the app. Call it
  /// in `build`.
  void listenToTickets(
    LiveConnection connection, {
    required void Function(TicketEvent event) onEvent,
    required void Function() onReadAgain,
  }) {
    final events = connection.events.listen((raw) {
      if (ticketEventOf(raw) case final event?) onEvent(event);
    });
    final gaps = connection.readAgain.listen((_) => onReadAgain());
    listen(appActiveProvider, (_, active) {
      if (active) onReadAgain();
    });
    onDispose(() {
      unawaited(events.cancel());
      unawaited(gaps.cancel());
    });
  }
}

/// One file of a message, and the ticket it belongs to.
typedef TicketFile = ({TicketAccess access, TicketAttachment file});

/// The download of one file of a conversation.
final class TicketFileController extends AccountActionNotifier<DownloadedFile> {
  TicketFileController(this.target);

  final TicketFile target;

  /// Cancels the download when somebody signs in or out, or nobody looks any more.
  late RequestCancellation _cancellation;

  @override
  ActionState<DownloadedFile> build() {
    final cancellation = _cancellation = RequestCancellation();
    ref.onDispose(cancellation.cancel);
    return super.build();
  }

  /// The file, or null when it failed or another download of it runs.
  Future<DownloadedFile?> download() => perform(
    () => ref.read(supportRepositoryProvider).download(target.access, target.file, cancellation: _cancellation),
  );
}

final ticketFileProvider = NotifierProvider.autoDispose
    .family<TicketFileController, ActionState<DownloadedFile>, TicketFile>(TicketFileController.new);
