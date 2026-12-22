import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/features/support/domain/conversation.dart';
import 'package:imei_hub/features/support/domain/reply_box.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';

DateTime _at(int hour, [int minute = 0, int second = 0]) => DateTime.utc(2026, 11, 15, hour, minute, second);

TicketMessage _message(int id, MessageSender from, {String? body}) =>
    TicketMessage(id: id, from: from, body: body ?? 'message $id', createdAt: _at(10, 0, id));

TicketMessage _mine(int id) => _message(id, MessageSender.you);
TicketMessage _theirs(int id) => _message(id, MessageSender.support);

Ticket _ticket({
  TicketStatus status = TicketStatus.open,
  DateTime? updatedAt,
  DateTime? resolvedAt,
  List<TicketMessage>? messages,
  int seenByYou = 0,
  int seenBySupport = 0,
}) => Ticket(
  number: 'T-1042',
  subject: 'A question',
  category: TicketCategory.other,
  status: status,
  orderId: null,
  createdAt: _at(9),
  updatedAt: updatedAt ?? _at(10, 0, 10),
  resolvedAt: resolvedAt,
  messages: messages ?? [_mine(1), _theirs(2)],
  seenByYou: seenByYou,
  seenBySupport: seenBySupport,
);

Conversation _start({TicketStatus status = TicketStatus.open, DateTime? updatedAt, List<TicketMessage>? messages}) =>
    Conversation.of(_ticket(status: status, updatedAt: updatedAt, messages: messages));

List<int> _ids(Conversation conversation) => [for (final message in conversation.messages) message.id];

void main() {
  group('the first read', () {
    test('keeps the messages by id, each once, with the marks of the server', () {
      final state = Conversation.of(
        _ticket(messages: [_mine(3), _mine(1), _theirs(2), _theirs(2)], seenByYou: 2, seenBySupport: 1),
      );
      expect(_ids(state), [1, 2, 3]);
      expect((state.seenByYou, state.seenBySupport), (2, 1));
    });
  });

  group('messages', () {
    test('a late one takes its place by id', () {
      final state = _start().withMessage(_theirs(5)).withMessage(_mine(4));
      expect(_ids(state), [1, 2, 4, 5]);
    });

    test('a known id changes nothing', () {
      final state = _start();
      expect(state.withMessage(_message(2, MessageSender.support, body: 'again')), same(state));
    });

    test('the answer of the sending and the event of the same message give one, in both orders', () {
      final answerFirst = _start().sent(_mine(6));
      expect(answerFirst.withMessage(_mine(6)), same(answerFirst));
      expect(_ids(_start().withMessage(_mine(6)).sent(_mine(6))), [1, 2, 6]);
    });
  });

  group('the own answer', () {
    test('moves a pending ticket to open', () {
      expect(_start(status: TicketStatus.pending).sent(_mine(8)).status, TicketStatus.open);
    });

    test('leaves a resolved, open or new ticket as it is', () {
      for (final status in [TicketStatus.resolved, TicketStatus.open, TicketStatus.newTicket]) {
        expect(_start(status: status).sent(_mine(8)).status, status);
      }
    });

    test('moves the update time forward, never back', () {
      expect(_start(updatedAt: _at(9)).sent(_mine(8)).updatedAt, _at(10, 0, 8));
      expect(_start(updatedAt: _at(12)).sent(_mine(8)).updatedAt, _at(12));
    });
  });

  group('closed by a refusal', () {
    test('resolves the ticket and keeps the rest', () {
      final state = _start();
      final next = state.closed();
      expect(next.status, TicketStatus.resolved);
      expect(next.messages, state.messages);
      expect(next.updatedAt, state.updatedAt);
    });

    test('the event that follows brings the dates', () {
      final next = _start().closed().updated(
        status: TicketStatus.resolved,
        updatedAt: _at(10, 30),
        resolvedAt: _at(10, 30),
      );
      expect((next.status, next.resolvedAt), (TicketStatus.resolved, _at(10, 30)));
    });
  });

  group('never older data over newer', () {
    test('applies a newer update and ignores an older one', () {
      final state = _start();
      final newer = state.updated(status: TicketStatus.resolved, updatedAt: _at(10, 5), resolvedAt: _at(10, 5));
      expect((newer.status, newer.updatedAt), (TicketStatus.resolved, _at(10, 5)));
      expect(state.updated(status: TicketStatus.resolved, updatedAt: _at(9), resolvedAt: _at(9)), same(state));
    });

    test('a new read adds its messages and takes its newer status', () {
      final next = _start().snapshot(
        _ticket(
          status: TicketStatus.resolved,
          updatedAt: _at(10, 30),
          resolvedAt: _at(10, 30),
          messages: [_mine(1), _theirs(2), _theirs(3)],
          seenBySupport: 1,
        ),
      );
      expect(_ids(next), [1, 2, 3]);
      expect((next.status, next.resolvedAt, next.seenBySupport), (TicketStatus.resolved, _at(10, 30), 1));
    });

    test('an older read keeps the newer status but still learns messages and marks', () {
      final next = _start(
        status: TicketStatus.resolved,
        updatedAt: _at(11),
      ).snapshot(_ticket(updatedAt: _at(10), messages: [_mine(1), _theirs(2), _theirs(3)], seenByYou: 2));
      expect(next.status, TicketStatus.resolved);
      expect(_ids(next), [1, 2, 3]);
      expect(next.seenByYou, 2);
    });

    test('a read never removes a message or lowers a mark', () {
      final state = Conversation.of(_ticket(seenByYou: 5, seenBySupport: 4));
      final next = state.snapshot(_ticket(messages: [_mine(1)], seenByYou: 1, seenBySupport: 1));
      expect(_ids(next), [1, 2]);
      expect((next.seenByYou, next.seenBySupport), (5, 4));
    });
  });

  group('the seen marks', () {
    test('move forward only, one per side', () {
      var state = _start().read(MessageSender.support, 1);
      expect(state.read(MessageSender.support, 0), state);
      state = state.read(MessageSender.you, 2);
      expect((state.seenByYou, state.seenBySupport), (2, 1));
    });

    test('the receipt stands under the last own message only', () {
      var state = _start();
      expect(state.receipt, (messageId: 1, seen: false));
      state = state.sent(_mine(3));
      expect(state.receipt, (messageId: 3, seen: false));
      expect(state.read(MessageSender.support, 1).receipt, (messageId: 3, seen: false));
      expect(state.read(MessageSender.support, 3).receipt, (messageId: 3, seen: true));
    });

    test('there is no receipt before the person wrote', () {
      expect(_start(messages: [_theirs(2)]).receipt, isNull);
    });
  });

  group('the read mark', () {
    final state = Conversation.of(_ticket(messages: [_mine(1), _theirs(4)], seenByYou: 2));
    int? next({Conversation? of, int markedUpTo = 0, bool active = true, bool onScreen = true}) =>
        (of ?? state).nextReadMark(markedUpTo: markedUpTo, active: active, onScreen: onScreen);

    test('is the newest message of support', () {
      expect(next(), 4);
    });

    test('waits for an active app and the end on screen', () {
      expect(next(active: false), isNull);
      expect(next(onScreen: false), isNull);
    });

    test('is not sent twice, nor for what is already seen', () {
      expect(next(of: state.read(MessageSender.you, 4)), isNull);
      expect(next(of: state.read(MessageSender.you, 9)), isNull);
      expect(next(markedUpTo: 4), isNull);
      expect(next(of: _start(messages: [_mine(1)])), isNull);
    });

    test('is sent again for a newer message', () {
      expect(next(of: state.withMessage(_theirs(7)), markedUpTo: 4), 7);
    });
  });

  group('the reply box', () {
    test('is closed only for a resolved ticket', () {
      expect(ReplyBox.of(TicketStatus.resolved).closed, isTrue);
      for (final status in [TicketStatus.newTicket, TicketStatus.open, TicketStatus.pending, TicketStatus.unknown]) {
        expect(ReplyBox.of(status).closed, isFalse);
      }
    });

    test('stays the same while the status does not open or close it', () {
      final open = ReplyBox.of(TicketStatus.open).copyWith(draft: 'typing');
      expect(open.forStatus(TicketStatus.pending, hasFiles: true), same(open));
      final closed = ReplyBox.of(TicketStatus.resolved);
      expect(closed.forStatus(TicketStatus.resolved, hasFiles: false), same(closed));
    });

    test('closing while the person writes throws the draft away and says so', () {
      final box = ReplyBox.of(TicketStatus.open).copyWith(draft: 'half a sentence');
      final closed = box.forStatus(TicketStatus.resolved, hasFiles: false);
      expect((closed.closed, closed.discarded, closed.draft, closed.unsentText), (true, true, '', null));
      expect(ReplyBox.of(TicketStatus.open).forStatus(TicketStatus.resolved, hasFiles: true).discarded, isTrue);
    });

    test('closing an empty box says nothing about a draft', () {
      final box = ReplyBox.of(TicketStatus.open).copyWith(draft: '   ');
      expect(box.forStatus(TicketStatus.resolved, hasFiles: false).discarded, isFalse);
    });

    test('a message refused as closed keeps its text, which is not called discarded', () {
      final box = ReplyBox.of(TicketStatus.open).copyWith(draft: 'My last question');
      final closed = box.refusedAsClosed(box.draft).forStatus(TicketStatus.resolved, hasFiles: false);
      expect((closed.closed, closed.discarded, closed.unsentText), (true, false, 'My last question'));
    });

    test('a refusal that arrives after the close keeps the text too', () {
      final box = ReplyBox.of(TicketStatus.open).copyWith(draft: 'Late');
      final closed = box.forStatus(TicketStatus.resolved, hasFiles: false).refusedAsClosed('Late');
      expect((closed.discarded, closed.unsentText), (false, 'Late'));
    });

    test('a refused message of files only has nothing to copy', () {
      final closed = ReplyBox.of(TicketStatus.open)
          .refusedAsClosed('  ')
          .forStatus(TicketStatus.resolved, hasFiles: true);
      expect((closed.unsentText, closed.discarded), (null, false));
    });

    test('reopened, the refused text is in the box again; a discarded draft is not', () {
      final refused = ReplyBox.of(TicketStatus.open)
          .refusedAsClosed('Keep me')
          .forStatus(TicketStatus.resolved, hasFiles: false);
      expect(refused.forStatus(TicketStatus.open, hasFiles: false), const ReplyBox(closed: false, draft: 'Keep me'));
      final discarded = ReplyBox.of(TicketStatus.open)
          .copyWith(draft: 'gone')
          .forStatus(TicketStatus.resolved, hasFiles: false);
      expect(discarded.forStatus(TicketStatus.open, hasFiles: false), const ReplyBox(closed: false));
    });
  });

  group('the live link', () {
    test('is idle until it was live once', () {
      expect(LinkStatus.idle.after(isLive: false), LinkStatus.idle);
    });

    test('is live, then lost when it drops, and live again', () {
      final live = LinkStatus.idle.after(isLive: true);
      final lost = live.after(isLive: false);
      expect(
        (live, lost, lost.after(isLive: false), lost.after(isLive: true)),
        (LinkStatus.live, LinkStatus.lost, LinkStatus.lost, LinkStatus.live),
      );
    });
  });
}
