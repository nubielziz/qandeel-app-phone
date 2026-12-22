import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';

const _mib = 1024 * 1024;

UploadFile _file(String name, {String type = 'application/pdf', int size = 100}) =>
    UploadFile(name: name, mimeType: type, bytes: Uint8List(size));

AttachmentChip _chip(int key, AttachmentStatus status) =>
    AttachmentChip(key: key, name: 'file-$key.pdf', size: 10, status: status);

void main() {
  group('the pick of files', () {
    test('takes PDF, JPEG and PNG, judged by the extension when the system gave no type', () {
      final files = [
        _file('a.pdf'),
        _file('b.jpg', type: 'image/jpeg'),
        _file('c.png', type: 'image/png'),
        _file('d.PDF', type: ''),
        _file('e.jpeg', type: ''),
      ];
      final plan = planPicks(0, files);
      expect(plan.accepted, [0, 1, 2, 3, 4]);
      expect(plan.refused, isEmpty);
      expect(plan.leftOut, isFalse);
    });

    test('refuses another type, an empty file and a large one, and judges the type first', () {
      final plan = planPicks(0, [
        _file('a.pdf'),
        _file('tool.exe', type: 'application/x-msdownload'),
        _file('empty.png', type: 'image/png', size: 0),
        _file('big.pdf', size: 5 * _mib + 1),
        _file('moving.gif', type: 'image/gif', size: 0),
        _file('noext', type: ''),
        _file('full.pdf', size: 5 * _mib),
      ]);
      expect(plan.accepted, [0, 6]);
      expect(plan.refused, const {
        1: FieldIssue('type'),
        2: FieldIssue('empty_file'),
        3: FieldIssue('too_large'),
        4: FieldIssue('type'),
        5: FieldIssue('type'),
      });
    });

    test('leaves out good files beyond five and says so; refused ones never count', () {
      final plan = planPicks(3, [
        _file('bad.gif', type: 'image/gif'),
        _file('a.pdf'),
        _file('b.pdf'),
        _file('c.pdf'),
        _file('d.pdf'),
      ]);
      expect(plan.accepted, [1, 2]);
      expect(plan.refused.keys, [0]);
      expect(plan.leftOut, isTrue);
      expect(issueText(const Attachments(leftOut: true).note!.code), 'You can attach up to 5 files to one message.');
    });
  });

  test('the chips count those that upload or are uploaded, in the order of the pick', () {
    final files = Attachments(
      chips: [
        _chip(1, const AttachmentStatus.done(901)),
        _chip(2, const AttachmentStatus.refused(FieldIssue('type'))),
        _chip(3, const AttachmentStatus.failed(NetworkFailure())),
        _chip(4, const AttachmentStatus.uploading()),
        _chip(5, const AttachmentStatus.done(905)),
      ],
    );
    expect(files.activeCount, 3);
    expect(files.fileIds, [901, 905]);
    expect(files.isUploading, isTrue);
    expect(files.note, isNull);
  });
}
