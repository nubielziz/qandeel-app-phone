import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/ticket_links.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/live/live_lifecycle.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/session/account_scope.dart';
import 'package:imei_hub/core/time/refresh_scheduler.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/support/application/attachment_uploads.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/conversation.dart';
import 'package:imei_hub/features/support/domain/reply_box.dart';
import 'package:imei_hub/features/support/domain/support_repository.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';
import 'package:imei_hub/features/support/domain/ticket_event.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

/// Who is signed in, once that is known; null while the stored session is being looked for.
final _whoProvider = Provider<({AccountScope? scope})?>(
  (ref) => switch (ref.watch(sessionControllerProvider)) {
    SignedIn(:final account) => (scope: account.scope),
    SignedOut() || SignInPending() => (scope: null),
    SessionRestoring() || SessionUnreachable() => null,
  },
);

/// A message that is on its way, or whose answer never came.
final class _Sent {
  _Sent({required this.draft, required this.files, required this.chips, required this.after});

  /// The text of the box as it was, which may have grown since.
  final String draft;

  /// How many files it carries, and all their chips, refused ones too.
  final int files;
  final Set<int> chips;

  /// The newest message there was before it.
  final int after;

  bool isIn(Conversation conversation) => conversation.messages.any(
    (message) =>
        message.id > after &&
        message.from == MessageSender.you &&
        message.body == draft.trim() &&
        message.attachments.length == files,
  );
}

/// One open conversation: the ticket, kept up to date, and what is being written under it.
///
/// It is read again whenever its stream becomes live or asks for it, when the app comes back, and every 30 seconds while
/// there is no live link.
final class ConversationController extends Notifier<ConversationState> {
  ConversationController(this.access);

  static const _pollEvery = Duration(seconds: 30);

  final TicketAccess access;

  /// Who was signed in when a link ticket was opened, and whether that has changed since: it is then closed for good. Both
  /// outlive a new `build`. A portal ticket goes with whoever is signed in now.
  ({AccountScope? scope})? _openedBy;
  bool _closed = false;
  bool _signedIn = false;

  late SupportRepository _repository;

  /// Cancelled when `build` runs again, the provider ends or the link does: nothing that started before is heard.
  RequestCancellation _life = RequestCancellation();
  late AttachmentUploads _uploads;
  RefreshScheduler? _scheduler;
  Timer? _poll;
  LiveConnection? _connection;
  LinkStatus _link = LinkStatus.idle;
  Future<Failure?>? _reading;
  bool _again = false;
  int _markedUpTo = 0;

  /// Null once its answer is there, or once the ticket shows it.
  _Sent? _sent;

  /// The last message the screen showed the end of the conversation under; null while the end is off screen.
  int? _shownUpTo;

  TicketChat? get _chat => switch (state) {
    ConversationReady(:final chat) => chat,
    _ => null,
  };

  @override
  ConversationState build() {
    final life = _life = RequestCancellation();
    ref.onDispose(life.cancel);
    final who = ref.watch(_whoProvider);
    if (access is TicketByToken) {
      _openedBy ??= who;
      if (_openedBy != null && who != null && who != _openedBy) _closed = true;
    }
    _signedIn = who?.scope != null;
    _scheduler = null;
    _poll = null;
    _connection = null;
    _link = LinkStatus.idle;
    _reading = null;
    _again = false;
    _markedUpTo = 0;
    _sent = null;
    _shownUpTo = null;
    if (_unreadable(who) case final unreadable?) {
      life.cancel();
      return unreadable;
    }

    _repository = ref.watch(supportRepositoryProvider);
    final files = ref.watch(filesRepositoryProvider);
    final uploads = _uploads = AttachmentUploads(
      send: (file, onProgress, cancellation) async => switch (access) {
        TicketByToken(:final token) => (await _repository.upload(
          token,
          file,
          onProgress: onProgress,
          cancellation: cancellation,
        )).id,
        TicketById() => (await files.upload(
          AccountFamily.client,
          file,
          onProgress: onProgress,
          cancellation: cancellation,
        )).id,
      },
      changed: _onFiles,
    );
    ref.onDispose(uploads.clear);
    final scheduler = _scheduler = RefreshScheduler(() => unawaited(_reload()));
    ref.onDispose(scheduler.dispose);
    _openStream();
    ref.listen(appActiveProvider, (_, active) {
      if (!active) return;
      _readSoon();
      _markRead();
    });
    final poll = _poll = Timer.periodic(_pollEvery, (_) {
      if (ref.read(appActiveProvider) && _connection?.status != LiveStatus.open) _readSoon();
    });
    ref.onDispose(poll.cancel);
    unawaited(_reload());
    return const ConversationLoading();
  }

  /// What stands here instead of the ticket when [who] cannot read it, or null. A portal ticket is private: only a merchant
  /// who is signed in reads it.
  ConversationState? _unreadable(({AccountScope? scope})? who) {
    if (_closed) return const ConversationClosed();
    if (access is TicketByToken) return null;
    if (who == null) return const ConversationLoading();
    try {
      ref.watchFamily(AccountFamily.client);
      return null;
    } on Failure catch (failure) {
      return ConversationFailed(failure);
    }
  }

  /// A token ticket has its own stream; a portal ticket hears the account's.
  void _openStream() {
    final connection = switch (access) {
      TicketByToken(:final token) => LiveConnection(
        open: (cursor, cancellation) => _repository.stream(token, cursor: cursor, cancellation: cancellation),
        clock: ref.watch(clockProvider),
        keyOf: _keyOf,
      ),
      TicketById() => ref.watch(accountStreamProvider),
    };
    if (connection == null) return;
    _connection = connection;
    ref.listenToTickets(connection, onEvent: _onEvent, onReadAgain: _readSoon);
    final changes = connection.statusChanges.listen(_onStatus);
    ref.onDispose(() => unawaited(changes.cancel()));
    if (access is TicketByToken) ref.runLive(connection);
    if (connection.status == LiveStatus.open) _link = LinkStatus.live;
  }

  /// A reconnect may repeat a message: it is the only event that must not count twice.
  static String? _keyOf(LiveStreamEvent event) => switch (event.data) {
    {'message': {'id': final Object id}} => '$id',
    _ => null,
  };

  /// Reads the ticket again. A failed read keeps what is on screen.
  Future<void> refresh() => _reload();

  /// Says whether the end of the conversation is on screen with [lastMessageId] drawn as its last message: only then are
  /// the messages of support marked read. Call it when that changes, and again once a newer last message is drawn.
  void seeEnd({required bool onScreen, required int lastMessageId}) {
    _shownUpTo = onScreen ? lastMessageId : null;
    _markRead();
  }

  /// The text in the reply box.
  void write(String text) {
    final chat = _chat;
    if (chat == null || chat.reply.closed) return;
    state = ConversationReady(chat.copyWith(reply: chat.reply.copyWith(draft: text)));
  }

  void pick(List<UploadFile> files) {
    final chat = _chat;
    if (chat == null || chat.reply.closed) return;
    state = ConversationReady(chat.copyWith(sendFailure: null));
    _uploads.pick(files);
  }

  void removeFile(int key) {
    if (_chat != null) _uploads.remove(key);
  }

  /// Sends what is written, with the uploaded files. True when it arrived; otherwise the chat says why and keeps the text.
  ///
  /// Nothing is sent twice: when the answer of a message is lost, the ticket says whether it arrived, at once and before anything
  /// else is sent.
  Future<bool> send() async {
    final chat = _chat;
    if (chat == null || chat.sending || chat.reply.closed) return false;
    if (_problemOf(chat) case final problem?) {
      state = ConversationReady(chat.copyWith(sendFailure: ValidationFailure([problem])));
      return false;
    }
    final life = _life;
    state = ConversationReady(chat.copyWith(sending: true, sendFailure: null));
    if (_sent case final before?) {
      final unread = await _readFresh(life);
      if (life.isCancelled) return false;
      if (unread != null) return _notSent(unread);
      final now = _chat;
      if (now == null || now.reply.closed) return false;
      if (!identical(_sent, before)) {
        // It had arrived and is out of the box. What was added to it is not sent without another look at it.
        if (now.reply.draft != chat.reply.draft || now.attachments != chat.attachments) return true;
        state = ConversationReady(now.copyWith(sending: true));
      }
    }
    final Attachments(:fileIds, :chips) = chat.attachments;
    // A file picked while this one is on its way belongs to the next.
    final sent = _sent = _Sent(
      draft: chat.reply.draft,
      files: fileIds.length,
      chips: {for (final chip in chips) chip.key},
      after: _chat?.conversation.messages.lastOrNull?.id ?? 0,
    );
    try {
      final message = await _repository.send(access, body: sent.draft.trim(), fileIds: fileIds);
      if (life.isCancelled) return true;
      if (_chat case final now?) {
        // The live stream may have brought it first, and another one be on its way by now.
        final rest = identical(_sent, sent) ? _withoutSent(now, sent) : now;
        _show(rest.copyWith(conversation: now.conversation.sent(message)));
      }
      return true;
    } on Failure catch (failure) {
      if (_isOver(life)) return false;
      if (_isGone(failure)) {
        _end();
        return false;
      }
      if (failure.code == ApiCodes.ticketResolved) {
        _sent = null;
        _closeRefused(sent.draft);
        return false;
      }
      if (failure.isOutcomeUnknown) {
        await _readFresh(life);
        if (life.isCancelled) return false;
      }
      if (!identical(_sent, sent)) return true;
      if (!failure.isOutcomeUnknown) _sent = null;
      return _notSent(failure);
    }
  }

  bool _notSent(Failure failure) {
    if (_chat case final chat?) state = ConversationReady(chat.copyWith(sending: false, sendFailure: failure));
    return false;
  }

  /// [chat] without what was [sent] in its reply box. What was added to the text meanwhile stays.
  TicketChat _withoutSent(TicketChat chat, _Sent sent) {
    _sent = null;
    _uploads.removeSent(sent.chips);
    final draft = chat.reply.draft;
    return chat.copyWith(
      sending: false,
      sendFailure: null,
      attachments: _uploads.value,
      reply: chat.reply.copyWith(
        draft: draft.startsWith(sent.draft) ? draft.substring(sent.draft.length).trimLeft() : draft,
        discarded: false,
      ),
    );
  }

  static FieldFailure? _problemOf(TicketChat chat) {
    final body = chat.reply.draft.trim();
    if (chat.attachments.isUploading) return const FieldFailure(field: 'fileIds', code: 'uploads_running');
    if (body.isEmpty && chat.attachments.fileIds.isEmpty) return const FieldFailure(field: 'body', code: 'required');
    if (body.length > ticketMessageMax) return const FieldFailure(field: 'body', code: 'too_long');
    return null;
  }

  /// Whether what started in [life] is over. A change of the session ends it only when `build` runs again, and reading the
  /// state runs a waiting `build`: ask here before an answer is used.
  bool _isOver(RequestCancellation life) {
    // A life that has ended is left at that: there may be no state to read any more.
    if (!life.isCancelled) state;
    return life.isCancelled;
  }

  void _readSoon() {
    if (!_life.isCancelled) _scheduler?.request();
  }

  /// Reads the ticket as it is from now on: a read that already runs may have missed what just happened. Answers why it could not.
  Future<Failure?> _readFresh(RequestCancellation life) async {
    await _reading;
    return life.isCancelled ? null : _reload();
  }

  /// One read at a time; a wish during a read gives one more after it.
  Future<Failure?> _reload() {
    if (_reading case final running?) {
      _again = true;
      return running;
    }
    final life = _life;
    return _reading = _read().whenComplete(() {
      if (life.isCancelled) return;
      _reading = null;
      if (_again) {
        _again = false;
        _readSoon();
      }
    });
  }

  Future<Failure?> _read() async {
    final life = _life;
    if (life.isCancelled) return null;
    try {
      final ticket = await _repository.read(access, cancellation: life);
      if (!_isOver(life)) _onTicket(ticket);
      return null;
    } on Failure catch (failure) {
      if (_isOver(life) || failure is CancelledFailure) return null;
      // A token the API cannot even read is a link that never worked.
      if (_isGone(failure) || access is TicketByToken && failure is ApiFailure && failure.status == 422) {
        _end();
      } else if (_chat == null) {
        state = ConversationFailed(failure);
      }
      return failure;
    }
  }

  void _onTicket(Ticket ticket) {
    final chat = _chat;
    final conversation = chat?.conversation.snapshot(ticket) ?? Conversation.of(ticket);
    final newTicket = newTicketDestination(signedIn: _signedIn, orderId: ticket.orderId);
    final order = ticketOrder(access, ticket.orderId);
    _show(
      chat?.copyWith(ticket: ticket, conversation: conversation, order: order, newTicket: newTicket) ??
          TicketChat(
            ticket: ticket,
            conversation: conversation,
            reply: ReplyBox.of(conversation.status),
            link: _link,
            order: order,
            newTicket: newTicket,
          ),
    );
  }

  /// Shows [chat] with the reply box its status asks for, and marks what is on screen as read.
  void _show(TicketChat chat) {
    if (_sent case final sent? when sent.isIn(chat.conversation)) return _show(_withoutSent(chat, sent));
    final reply = chat.reply.forStatus(chat.conversation.status, hasFiles: chat.attachments.chips.isNotEmpty);
    var next = chat.copyWith(reply: reply);
    if (reply.closed && !chat.reply.closed) {
      _uploads.clear();
      next = next.copyWith(attachments: _uploads.value, sending: false, sendFailure: null);
    }
    state = ConversationReady(next);
    _markRead();
  }

  void _closeRefused(String text) {
    final chat = _chat;
    if (chat == null) return;
    _show(
      chat.copyWith(sending: false, reply: chat.reply.refusedAsClosed(text), conversation: chat.conversation.closed()),
    );
    _readSoon();
  }

  void _onFiles(Failure? failure) {
    final chat = _chat;
    if (chat == null) return;
    if (failure != null && access is TicketByToken && _isGone(failure)) return _end();
    if (failure?.code == ApiCodes.ticketResolved) return _closeRefused(chat.reply.draft);
    state = ConversationReady(chat.copyWith(attachments: _uploads.value));
  }

  void _onStatus(LiveStatus status) {
    final next = _link.after(isLive: status == LiveStatus.open);
    final becameLive = next == LinkStatus.live && _link != LinkStatus.live;
    _link = next;
    // A refused stream may mean that the link has ended: the ticket itself says.
    if (becameLive || status == LiveStatus.stopped) _readSoon();
    if (_chat case final chat?) state = ConversationReady(chat.copyWith(link: next));
  }

  void _onEvent(TicketEvent event) {
    if (_life.isCancelled) return;
    final chat = _chat;
    final id = switch (access) {
      TicketById(:final id) => id,
      TicketByToken() => null,
    };
    // The account's stream speaks of all its tickets. A token's stream has one, known by its number after the first read.
    final mine = chat == null && access is TicketByToken || event.isAbout(id: id, number: chat?.ticket.number);
    if (!mine) return;
    // Nothing to add it to yet: the read that runs may be older than the event.
    if (chat == null) return _readSoon();
    final conversation = chat.conversation;
    _show(
      chat.copyWith(
        conversation: switch (event) {
          TicketMessageCreated(:final message) => conversation.withMessage(message),
          TicketUpdated(:final status, :final updatedAt, :final resolvedAt) => conversation.updated(
            status: status,
            updatedAt: updatedAt,
            resolvedAt: resolvedAt,
          ),
          TicketRead(:final by, :final upToMessageId) => conversation.read(by, upToMessageId),
        },
      ),
    );
  }

  void _markRead() {
    final chat = _chat;
    if (chat == null || _life.isCancelled) return;
    final upTo = chat.conversation.nextReadMark(
      markedUpTo: _markedUpTo,
      active: ref.read(appActiveProvider),
      onScreen: _shownUpTo == chat.conversation.messages.lastOrNull?.id,
    );
    if (upTo == null) return;
    final before = _markedUpTo;
    _markedUpTo = upTo;
    unawaited(_sendReadMark(upTo, before));
  }

  Future<void> _sendReadMark(int upTo, int before) async {
    final life = _life;
    try {
      await _repository.markRead(access, upTo);
      if (life.isCancelled) return;
      if (_chat case final chat?) _show(chat.copyWith(conversation: chat.conversation.read(MessageSender.you, upTo)));
    } on Failure {
      // Forgotten, so the next change tries again.
      if (!life.isCancelled && _markedUpTo == upTo) _markedUpTo = before;
    }
  }

  static bool _isGone(Failure failure) => failure is ApiFailure && failure.status == 404;

  /// The link is over: nothing more is asked, and a guest's saved token is forgotten.
  void _end() {
    _life.cancel();
    _scheduler?.dispose();
    _poll?.cancel();
    _uploads.clear();
    if (access case TicketByToken(:final token)) {
      _connection?.stop();
      // The link has ended either way: a token that stayed on the device finds that out again when it is opened.
      ref.read(guestTicketsProvider).forget(token).ignore();
    }
    state = const ConversationEnded();
  }
}

final conversationProvider = NotifierProvider.autoDispose
    .family<ConversationController, ConversationState, TicketAccess>(ConversationController.new);
