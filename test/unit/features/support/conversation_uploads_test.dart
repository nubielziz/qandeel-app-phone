import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'support_server.dart';

const _link = TicketByToken(token);
const _portal = TicketById(7);
const _upload = '/store/v1/tickets/{token}/files';
const _messages = '/store/v1/tickets/{token}/messages';

void main() {
  late TestApp app;
  late SupportServer server;

  setUp(() {
    app = TestApp();
    server = SupportServer(app);
  });

  TicketChat chatOf([TicketAccess access = _link]) =>
      (app.container.read(conversationProvider(access)) as ConversationReady).chat;
  ConversationController controllerOf([TicketAccess access = _link]) =>
      app.container.read(conversationProvider(access).notifier);
  List<AttachmentStatus> statuses() => [for (final chip in chatOf().attachments.chips) chip.status];

  Future<void> open([TicketAccess access = _link]) async {
    app.container.read(sessionControllerProvider);
    await pumpEventQueue();
    app.watch(conversationProvider(access));
    await pumpEventQueue();
  }

  /// Answers each upload with the next of these ids.
  void accept(List<int> ids) {
    for (final id in ids) {
      app.api.on('POST', _upload, (_) => FakeReply(201, storedFile(id)));
    }
  }

  Completer<FakeReply> hold() {
    final answer = Completer<FakeReply>();
    app.api.on('POST', _upload, (_) => answer.future);
    return answer;
  }

  test('a file of a link ticket goes to the ticket and travels with the message in the order picked', () async {
    accept([901, 902]);
    app.api.on('POST', _messages, (_) => FakeReply(201, messageJson(3, from: 'you')));
    await open();
    controllerOf().pick([pdf('a.pdf'), pdf('b.pdf')]);
    await pumpEventQueue();
    expect(statuses(), const [AttachmentStatus.done(901), AttachmentStatus.done(902)]);
    expect(app.api.sent('POST', _upload), hasLength(2));

    expect(await controllerOf().send(), isTrue);
    expect(app.api.sent('POST', _messages).single.body, {
      'body': '',
      'fileIds': [901, 902],
    });
    expect(chatOf().attachments.chips, isEmpty);
  });

  test('a file of a portal ticket goes to the files of the account', () async {
    app.api.on('POST', '/client/files', (_) => FakeReply(201, storedFile(905)));
    await app.signIn(AccountFamily.client);
    await open(_portal);
    controllerOf(_portal).pick([pdf()]);
    await pumpEventQueue();
    expect(chatOf(_portal).attachments.fileIds, [905]);
    expect(app.api.sent('POST', _upload), isEmpty);
  });

  test('a customer uploads to the ticket, not to the account', () async {
    accept([901]);
    await app.signIn(AccountFamily.store);
    await open();
    controllerOf().pick([pdf()]);
    await pumpEventQueue();
    expect(app.api.sent('POST', _upload), hasLength(1));
    expect(app.api.sent('POST', '/store/v1/files'), isEmpty);
  });

  test('a sent message leaves no chip behind, so closing the ticket then throws nothing away', () async {
    app.api
      ..problem('POST', _upload, 500, 'INTERNAL_ERROR')
      ..on('POST', _messages, (_) => FakeReply(201, messageJson(3, from: 'you')));
    await open();
    server.send(ready);
    controllerOf()
      ..write('hello')
      ..pick([UploadFile(name: 'a.gif', mimeType: 'image/gif', bytes: Uint8List(1)), pdf()]);
    await pumpEventQueue();
    expect(statuses(), [isA<AttachmentRefused>(), isA<AttachmentFailed>()]);

    expect(await controllerOf().send(), isTrue);
    expect(chatOf().attachments.chips, isEmpty);
    server.send(updatedFrame('resolved', 5));
    await pumpEventQueue();
    expect((chatOf().reply.closed, chatOf().reply.discarded), (true, false));
  });

  test('a file picked while a message is on its way stays for the next one', () async {
    accept([901, 902]);
    final answer = Completer<FakeReply>();
    app.api.on('POST', _messages, (_) => answer.future);
    await open();
    controllerOf().pick([pdf('a.pdf')]);
    await pumpEventQueue();
    final sending = controllerOf().send();
    controllerOf().pick([pdf('b.pdf')]);
    await pumpEventQueue();
    answer.complete(FakeReply(201, messageJson(3, from: 'you')));
    expect(await sending, isTrue);
    expect([for (final chip in chatOf().attachments.chips) chip.name], ['b.pdf']);
    expect(chatOf().attachments.fileIds, [902]);
  });

  test('a message waits for the files that are uploading', () async {
    final answer = hold();
    app.api.on('POST', _messages, (_) => FakeReply(201, messageJson(3, from: 'you')));
    await open();
    controllerOf()
      ..write('Here it is')
      ..pick([pdf()]);
    await pumpEventQueue();
    expect(await controllerOf().send(), isFalse);
    expect((chatOf().sendFailure! as ValidationFailure).fields.single.code, 'uploads_running');
    expect(app.api.sent('POST', _messages), isEmpty);

    answer.complete(FakeReply(201, storedFile(901)));
    await pumpEventQueue();
    expect(await controllerOf().send(), isTrue);
  });

  test('shows how much is sent', () async {
    accept([901]);
    await open();
    final seen = <AttachmentStatus>[];
    app.container.listen(conversationProvider(_link), (_, state) {
      if (state is ConversationReady) {
        seen.addAll([for (final chip in state.chat.attachments.chips) chip.status]);
      }
    });
    controllerOf().pick([pdf('big.pdf', 1024 * 1024)]);
    await pumpEventQueue();
    final running = seen.whereType<AttachmentUploading>().toList();
    expect(running.length, greaterThan(2));
    expect(running.last.sent, running.last.total);
    expect(seen.last, const AttachmentStatus.done(901));
  });

  test('the app refuses what does not fit and sends the rest, five at most', () async {
    accept([901, 902, 903, 904, 905]);
    await open();
    controllerOf().pick([pdf('big.pdf', 5 * 1024 * 1024 + 1), for (var i = 0; i < 6; i++) pdf('$i.pdf')]);
    await pumpEventQueue();
    final files = chatOf().attachments;
    expect(files.chips.first.status, const AttachmentStatus.refused(FieldIssue('too_large')));
    expect(files.fileIds, hasLength(5));
    expect(files.note, const FieldIssue('attachment_limit'));
    expect(app.api.sent('POST', _upload), hasLength(5));

    controllerOf().removeFile(files.chips.last.key);
    expect(chatOf().attachments.note, isNull);
    expect(chatOf().attachments.activeCount, 4);
  });

  test('the refusals of the server stand on the chip', () async {
    app.api
      ..problem('POST', _upload, 413, 'PAYLOAD_TOO_LARGE')
      ..problem('POST', _upload, 422, 'VALIDATION_FAILED', errors: [(field: 'file', code: 'quota')])
      ..problem('POST', _upload, 500, 'INTERNAL_ERROR');
    await open();
    for (final name in ['a.pdf', 'b.pdf', 'c.pdf']) {
      controllerOf().pick([pdf(name)]);
      await pumpEventQueue();
    }
    expect(statuses().take(2), const [
      AttachmentStatus.refused(FieldIssue('too_large')),
      AttachmentStatus.refused(FieldIssue('quota')),
    ]);
    expect((statuses().last as AttachmentFailed).failure.code, 'INTERNAL_ERROR');
    expect(chatOf().reply.closed, isFalse);
    expect(app.api.sent('POST', _upload), hasLength(3));
  });

  test('a file of a resolved ticket closes the box and keeps the text', () async {
    app.api.problem('POST', _upload, 409, 'TICKET_RESOLVED');
    await open();
    server.ticket = ticketJson(status: 'resolved', updated: 5);
    controllerOf()
      ..write('About this file')
      ..pick([pdf()]);
    await pumpEventQueue();
    final chat = chatOf();
    expect((chat.reply.closed, chat.reply.unsentText), (true, 'About this file'));
    expect(chat.attachments.chips, isEmpty);
  });

  test('an upload to a link that has ended ends the conversation', () async {
    app.api.problem('POST', _upload, 404, 'NOT_FOUND');
    await open();
    controllerOf().pick([pdf()]);
    await pumpEventQueue();
    expect(app.container.read(conversationProvider(_link)), isA<ConversationEnded>());
  });

  test('a removed chip cancels its upload, and a late answer changes nothing', () async {
    final answer = hold();
    await open();
    controllerOf().pick([pdf()]);
    await pumpEventQueue();
    controllerOf().removeFile(chatOf().attachments.chips.single.key);
    answer.complete(FakeReply(201, storedFile(901)));
    await pumpEventQueue();
    expect(chatOf().attachments.chips, isEmpty);
  });

  test('closing the ticket while a file uploads drops it, and its late answer changes nothing', () async {
    final answer = hold();
    await open();
    server.send(ready);
    controllerOf().pick([pdf()]);
    await pumpEventQueue();
    server.send(updatedFrame('resolved', 5));
    await pumpEventQueue();
    answer.complete(FakeReply(201, storedFile(901)));
    await pumpEventQueue();
    expect(chatOf().attachments.chips, isEmpty);
    expect(chatOf().reply.discarded, isTrue);
  });

  test('a sign-out during an upload leaves nothing behind', () async {
    final answer = Completer<FakeReply>();
    app.api
      ..on('POST', '/client/files', (_) => answer.future)
      ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await app.signIn(AccountFamily.client);
    await open(_portal);
    controllerOf(_portal).pick([pdf()]);
    await pumpEventQueue();
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    answer.complete(FakeReply(201, storedFile(905)));
    await pumpEventQueue();
    final state = app.container.read(conversationProvider(_portal)) as ConversationFailed;
    expect((state.failure as ApiFailure).status, 401);
  });
}
