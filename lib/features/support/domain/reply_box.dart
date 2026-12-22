import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';

part 'reply_box.freezed.dart';

/// The bottom of a conversation: the text being written while the ticket is open, a notice once it is [closed].
@Freezed(toStringOverride: false)
sealed class ReplyBox with _$ReplyBox {
  const ReplyBox._();

  const factory ReplyBox({
    required bool closed,

    /// The text in the box.
    @Default('') String draft,

    /// The ticket was closed while the person was writing, and what they wrote was thrown away.
    @Default(false) bool discarded,

    /// The text of a message the API refused because the ticket was closed.
    String? unsent,
  }) = _ReplyBox;

  factory ReplyBox.of(TicketStatus status) => ReplyBox(closed: status == TicketStatus.resolved);

  /// The box once the ticket has [status]. A reopened ticket gets its refused text back.
  ReplyBox forStatus(TicketStatus status, {required bool hasFiles}) {
    final closing = status == TicketStatus.resolved;
    if (closing == closed) return this;
    if (!closing) return ReplyBox(closed: false, draft: unsent ?? '');
    final drafting = hasFiles || draft.trim().isNotEmpty;
    return ReplyBox(closed: true, discarded: drafting && unsent == null, unsent: unsent);
  }

  /// Keeps [text], which the API refused as closed, so that it is not lost.
  ReplyBox refusedAsClosed(String text) => copyWith(unsent: text, discarded: false);

  /// The refused text worth showing, or null: a message of files only leaves nothing to copy.
  String? get unsentText => (unsent?.trim().isEmpty ?? true) ? null : unsent;
}
