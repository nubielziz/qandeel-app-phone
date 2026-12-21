import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _mib = 1024 * 1024;
const UploadSlot _receipt = (name: 'receipt', use: FileUse.document);

UploadFile _pdf({int size = 1000, String name = 'receipt.pdf', String type = 'application/pdf'}) =>
    UploadFile(name: name, mimeType: type, bytes: Uint8List(size));

void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  UploadState stateOf(UploadSlot slot) => app.container.read(fileUploadProvider(slot));

  /// The controller of a slot that a screen shows.
  FileUploadController slotOf(UploadSlot slot) {
    app.watch(fileUploadProvider(slot));
    return app.container.read(fileUploadProvider(slot).notifier);
  }

  /// Holds the answer of the merchant's upload route until the test gives one.
  Completer<FakeReply> holdUpload() {
    final answer = Completer<FakeReply>();
    app.api.on('POST', '/client/files', (_) => answer.future);
    return answer;
  }

  Future<void> signOut() async {
    app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
  }

  group('an upload', () {
    test('of a retail account goes to the shop route and keeps the stored file', () async {
      app.api.example('POST', '/store/v1/files');
      await app.signIn(AccountFamily.store);
      await slotOf(_receipt).upload(_pdf());
      final file = (stateOf(_receipt) as UploadDone).file;
      expect(file.id, 9010);
      expect(file.name, 'cliq-receipt.pdf');
      expect(file.size, 48213);
      expect(file.mimeType, 'application/pdf');
      expect(file.createdAt, DateTime.utc(2026, 11, 7, 10, 15));
      final sent = String.fromCharCodes(app.api.sent('POST', '/store/v1/files').single.rawBody);
      expect(sent, contains('name="file"; filename="receipt.pdf"'));
    });

    test('of a merchant goes to the portal route, typed by its extension when the system gave no type', () async {
      app.api.example('POST', '/client/files');
      await app.signIn(AccountFamily.client);
      await slotOf(_receipt).upload(_pdf(name: 'Scan.JPG', type: ''));
      expect(stateOf(_receipt), isA<UploadDone>());
      final sent = String.fromCharCodes(app.api.sent('POST', '/client/files').single.rawBody);
      expect(sent, contains('content-type: image/jpeg'));
    });

    test('of an order file whose system type is not a media type is sent as plain bytes', () async {
      app.api.example('POST', '/client/files');
      await app.signIn(AccountFamily.client);
      const UploadSlot slot = (name: 'order', use: FileUse.orderInput);
      await slotOf(slot).upload(_pdf(name: 'firmware.zip', type: 'zip'));
      expect(stateOf(slot), isA<UploadDone>());
      final sent = String.fromCharCodes(app.api.sent('POST', '/client/files').single.rawBody);
      expect(sent, contains('content-type: application/octet-stream'));
    });

    test('tells how many bytes are sent', () async {
      app.api.example('POST', '/client/files');
      await app.signIn(AccountFamily.client);
      final states = <UploadState>[];
      app.container.listen(fileUploadProvider(_receipt), (_, state) => states.add(state));
      await app.container.read(fileUploadProvider(_receipt).notifier).upload(_pdf());
      final running = states.whereType<UploadRunning>().toList();
      expect(running.first.sent, 0);
      expect(running.last.sent, running.last.total);
      expect(running.last.total, greaterThan(1000));
      expect(states.last, isA<UploadDone>());
    });

    test('counts a large file piece by piece', () async {
      app.api.example('POST', '/client/files');
      await app.signIn(AccountFamily.client);
      final sent = <int>[];
      app.container.listen(fileUploadProvider(_receipt), (_, state) {
        if (state is UploadRunning) sent.add(state.sent);
      });
      await app.container.read(fileUploadProvider(_receipt).notifier).upload(_pdf(size: 3 * _mib));
      for (var i = 1; i < sent.length; i++) {
        expect(sent[i] - sent[i - 1], inInclusiveRange(1, 64 * 1024));
      }
      expect(sent.last, greaterThan(3 * _mib));
    });

    test('sends nothing for a file that does not fit its use', () async {
      await app.signIn(AccountFamily.store);
      await slotOf(_receipt).upload(_pdf(size: 5 * _mib + 1));
      expect((stateOf(_receipt) as UploadRefused).issue, const FieldIssue('too_large'));
      expect(app.api.sent('POST', '/store/v1/files'), isEmpty);
    });

    test('of a merchant receipt of 25 MiB is sent', () async {
      app.api.example('POST', '/client/files');
      await app.signIn(AccountFamily.client);
      const UploadSlot slot = (name: 'transfer', use: FileUse.merchantReceipt);
      await slotOf(slot).upload(_pdf(size: 25 * _mib));
      expect(stateOf(slot), isA<UploadDone>());
      expect(app.api.sent('POST', '/client/files').single.rawBody.length, greaterThan(25 * _mib));
    });

    test('while one runs or is stored, no other file is taken until "remove"', () async {
      final answer = holdUpload();
      await app.signIn(AccountFamily.client);
      final slot = slotOf(_receipt);
      final first = slot.upload(_pdf());
      await slot.upload(_pdf(name: 'second.pdf'));
      await pumpEventQueue();
      answer.complete(FakeReply(201, _stored));
      await first;
      await slot.upload(_pdf(name: 'third.pdf', size: 0));
      expect(stateOf(_receipt), isA<UploadDone>());
      expect(app.api.sent('POST', '/client/files'), hasLength(1));

      slot.remove();
      expect(stateOf(_receipt), isA<UploadIdle>());
      app.api.example('POST', '/client/files');
      await slot.upload(_pdf());
      expect(stateOf(_receipt), isA<UploadDone>());
    });

    test('takes another file after a refused or a failed one, and never repeats itself', () async {
      app.api.on('POST', '/client/files', (_) => FakeReply.unreachable());
      await app.signIn(AccountFamily.client);
      final slot = slotOf(_receipt);
      await slot.upload(_pdf(size: 0));
      expect(stateOf(_receipt), isA<UploadRefused>());
      await slot.upload(_pdf());
      expect((stateOf(_receipt) as UploadFailed).failure, isA<NetworkFailure>());
      expect(app.api.sent('POST', '/client/files'), hasLength(1));

      app.api.example('POST', '/client/files');
      await slot.upload(_pdf());
      expect(stateOf(_receipt), isA<UploadDone>());
    });

    test('shows each refusal about the file as its issue, and any other as a failure', () async {
      app.api
        ..problem('POST', '/client/files', 413, 'PAYLOAD_TOO_LARGE')
        ..problem('POST', '/client/files', 422, 'VALIDATION_FAILED', errors: [(field: 'file', code: 'type')])
        ..problem('POST', '/client/files', 422, 'VALIDATION_FAILED', errors: [(field: 'file', code: 'empty')])
        ..problem('POST', '/client/files', 422, 'VALIDATION_FAILED', errors: [(field: 'file', code: 'too_large')])
        ..problem('POST', '/client/files', 422, 'VALIDATION_FAILED', errors: [(field: 'file', code: 'quota')])
        ..problem('POST', '/client/files', 429, 'RATE_LIMITED');
      await app.signIn(AccountFamily.client);
      const UploadSlot slot = (name: 'order', use: FileUse.orderInput);
      final upload = slotOf(slot);
      for (final code in ['too_large_25mb', 'type', 'empty_file', 'too_large_25mb', 'quota']) {
        await upload.upload(_pdf());
        expect((stateOf(slot) as UploadRefused).issue, FieldIssue(code));
      }
      await upload.upload(_pdf());
      expect((stateOf(slot) as UploadFailed).failure.code, ApiCodes.rateLimited);
    });

    test('that is removed while it runs is cancelled and stays forgotten', () async {
      final answer = holdUpload();
      await app.signIn(AccountFamily.client);
      final slot = slotOf(_receipt);
      final upload = slot.upload(_pdf());
      await pumpEventQueue();
      slot.remove();
      // It ends without an answer of the server.
      await upload;
      answer.complete(FakeReply(201, _stored));
      await pumpEventQueue();
      expect(stateOf(_receipt), isA<UploadIdle>());
    });

    test('ends with a sign-out', () async {
      holdUpload();
      await app.signIn(AccountFamily.client);
      final upload = slotOf(_receipt).upload(_pdf());
      await pumpEventQueue();
      await signOut();
      await upload;
      expect(stateOf(_receipt), isA<UploadIdle>());
    });

    test('of one account changes nothing for the next one', () async {
      holdUpload();
      await app.signIn(AccountFamily.client);
      final upload = slotOf(_receipt).upload(_pdf());
      await pumpEventQueue();
      await app.signIn(AccountFamily.client, account: {'id': 4321});
      await pumpEventQueue();
      await upload;
      expect(stateOf(_receipt), isA<UploadIdle>());
    });

    test('forgets its stored file after a sign-out', () async {
      app.api.example('POST', '/client/files');
      await app.signIn(AccountFamily.client);
      await slotOf(_receipt).upload(_pdf());
      await signOut();
      expect(stateOf(_receipt), isA<UploadIdle>());
    });

    test('is not sent while nobody is signed in', () async {
      await slotOf(_receipt).upload(_pdf());
      expect((stateOf(_receipt) as UploadFailed).failure.code, ApiCodes.unauthorized);
      expect(app.api.requests, isEmpty);
    });

    test('of one slot leaves the others alone', () async {
      app.api.example('POST', '/client/files');
      await app.signIn(AccountFamily.client);
      const UploadSlot other = (name: 'order', use: FileUse.orderInput);
      app.watch(fileUploadProvider(other));
      await slotOf(_receipt).upload(_pdf());
      expect(stateOf(other), isA<UploadIdle>());
    });
  });

  group('a download', () {
    ActionState<DownloadedFile> state() => app.container.read(fileDownloadProvider(7));

    FileDownloadController controller() {
      app.watch(fileDownloadProvider(7));
      return app.container.read(fileDownloadProvider(7).notifier);
    }

    void redirect() => app.api.reply(
      'GET',
      '/client/files/{id}',
      null,
      headers: {'location': 'https://files.example/object?signature=1'},
    );

    test('follows the link to the file', () async {
      redirect();
      app.api.on(
        'GET',
        '/object',
        (_) => FakeReply(200, 'data', {'content-disposition': 'attachment; filename="result.txt"'}),
      );
      await app.signIn(AccountFamily.client);
      final file = await controller().download();
      expect(file?.name, 'result.txt');
      expect(file?.bytes, 'data'.codeUnits);
      expect(state(), isA<ActionDone<DownloadedFile>>());
      expect(app.api.sent('GET', '/client/files/{id}').single.path, '/client/files/7');
    });

    test('is refused to a retail account without a request', () async {
      await app.signIn(AccountFamily.store);
      expect(await controller().download(), isNull);
      expect(state().failure?.code, ApiCodes.rankNotAllowed);
      expect(app.api.sent('GET', '/client/files/{id}'), isEmpty);
    });

    test('of a file that is not there for the account fails with 404', () async {
      app.api.problem('GET', '/client/files/{id}', 404, 'NOT_FOUND');
      await app.signIn(AccountFamily.client);
      expect(await controller().download(), isNull);
      expect(state().failure?.code, ApiCodes.notFound);
    });

    test('gives nothing after a sign-out', () async {
      final answer = Completer<FakeReply>();
      app.api.on('GET', '/client/files/{id}', (_) => answer.future);
      await app.signIn(AccountFamily.client);
      final download = controller().download();
      await pumpEventQueue();
      await signOut();
      expect(await download, isNull);
      expect(state(), isA<ActionIdle<DownloadedFile>>());
    });
  });
}

const _stored = {
  'id': 1,
  'filename': 'receipt.pdf',
  'size': 1000,
  'mime': 'application/pdf',
  'sha256': 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
  'createdAt': '2026-11-07T10:15:00.000Z',
};
