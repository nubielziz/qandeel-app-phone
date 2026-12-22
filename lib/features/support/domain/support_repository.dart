import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

/// Support tickets. A ticket is reached by the token of its link or, in the portal, by its id.
abstract interface class SupportRepository {
  /// The tickets of the account, newest activity first; no [statuses] means all of them.
  Future<Page<TicketRow>> list(
    AccountFamily family, {
    required int start,
    required int limit,
    Set<TicketStatus> statuses = const {},
    RequestCancellation? cancellation,
  });

  /// Opens a ticket for the signed-in account with the uploaded files [fileIds].
  Future<CreatedTicket> open(AccountFamily family, AccountTicketForm form, {required List<int> fileIds});

  /// Opens a ticket without an account.
  Future<CreatedTicket> openAsGuest(GuestTicketForm form, {required String humanToken});

  Future<Ticket> read(TicketAccess access, {RequestCancellation? cancellation});

  Future<TicketMessage> send(TicketAccess access, {required String body, required List<int> fileIds});

  /// Says that the person has seen the messages of support up to [upToMessageId].
  Future<void> markRead(TicketAccess access, int upToMessageId);

  /// Stores a file for the ticket with this token. Portal tickets take the files of the account instead.
  Future<TicketAttachment> upload(
    String token,
    UploadFile file, {
    void Function(int sent, int total)? onProgress,
    RequestCancellation? cancellation,
  });

  /// A file of a message.
  Future<DownloadedFile> download(TicketAccess access, TicketAttachment file, {RequestCancellation? cancellation});

  /// The live stream of the ticket with this token.
  Stream<ServerEvent> stream(String token, {String? cursor, RequestCancellation? cancellation});
}
