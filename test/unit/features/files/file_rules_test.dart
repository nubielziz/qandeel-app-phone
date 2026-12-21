import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/files/domain/file_size.dart';

const _mib = 1024 * 1024;

UploadFile _file(String name, String type, [int size = 1000]) =>
    UploadFile(name: name, mimeType: type, bytes: Uint8List(size));

String? _problem(String name, String type, {int size = 1000, FileUse use = FileUse.document}) =>
    checkFile(_file(name, type, size), use)?.code;

void main() {
  group('a receipt or an attachment', () {
    test('accepts PDF, JPEG and PNG up to 5 MiB', () {
      expect(_problem('a.pdf', 'application/pdf'), isNull);
      expect(_problem('a.jpg', 'image/jpeg'), isNull);
      expect(_problem('a.png', 'image/png', size: 5 * _mib), isNull);
      expect(_problem('a.pdf', 'Application/PDF'), isNull);
    });

    test('refuses another type, and judges a file with no type by its extension', () {
      expect(_problem('a.exe', 'application/x-msdownload'), 'type');
      expect(_problem('a.gif', 'image/gif'), 'type');
      expect(_problem('a.pdf', 'image/gif'), 'type');
      expect(_problem('a.PDF', ''), isNull);
      expect(_problem('a.jpg', ''), isNull);
      expect(_problem('a.jpeg', ''), isNull);
      expect(_problem('a.png', ''), isNull);
      expect(_problem('a.exe', ''), 'type');
      expect(_problem('apng', ''), 'type');
    });

    test('refuses an empty file and one over 5 MiB, naming the type first', () {
      expect(_problem('a.pdf', 'application/pdf', size: 0), 'empty_file');
      expect(_problem('a.pdf', 'application/pdf', size: 5 * _mib + 1), 'too_large');
      expect(_problem('a.exe', 'application/x-msdownload', size: 5 * _mib + 1), 'type');
      expect(_problem('a.exe', 'application/x-msdownload', size: 0), 'type');
    });
  });

  test('the receipt of a merchant may have 25 MiB, of the same types', () {
    const use = FileUse.merchantReceipt;
    expect(_problem('a.pdf', 'application/pdf', size: 25 * _mib, use: use), isNull);
    expect(_problem('a.pdf', 'application/pdf', size: 25 * _mib + 1, use: use), 'too_large_25mb');
    expect(_problem('a.pdf', 'application/pdf', size: 0, use: use), 'empty_file');
    expect(_problem('a.zip', 'application/zip', use: use), 'type');
  });

  test('the input file of an order may have any type, up to 25 MiB', () {
    const use = FileUse.orderInput;
    expect(_problem('a.zip', 'application/zip', size: 25 * _mib, use: use), isNull);
    expect(_problem('firmware', '', use: use), isNull);
    expect(_problem('a.zip', 'application/zip', size: 0, use: use), 'empty_file');
    expect(_problem('a.zip', 'application/zip', size: 25 * _mib + 1, use: use), 'too_large_25mb');
  });

  test('a file is sent with the system type, else with the one of its extension', () {
    String sentType(String name, String type) => fileToSend(_file(name, type)).mimeType;
    expect(sentType('a.bin', 'IMAGE/PNG'), 'image/png');
    expect(sentType('Scan.JPG', ''), 'image/jpeg');
    expect(sentType('a.pdf', ''), 'application/pdf');
    expect(sentType('a.bin', ''), 'application/octet-stream');
  });

  test('a system type the request cannot carry is sent without parameters, else as plain bytes', () {
    String sentType(String type) => fileToSend(_file('a.zip', type)).mimeType;
    expect(sentType('application/zip; name'), 'application/zip');
    for (final type in ['zip', 'application/', 'application/x zip', '; charset=utf-8']) {
      expect(sentType(type), 'application/octet-stream', reason: type);
    }
  });

  test('every issue of a file has a sentence of its own', () {
    const codes = ['type', 'empty_file', 'too_large', 'too_large_25mb', 'quota'];
    expect({for (final code in codes) issueText(code)}, hasLength(codes.length));
    expect([for (final code in codes) issueText(code)], isNot(contains('Check this field.')));
  });

  group('a refusal of the API', () {
    ApiFailure refusal(int status, String field, String code) => ApiFailure(
      status: status,
      code: ApiCodes.validationFailed,
      fields: [FieldFailure(field: field, code: code)],
    );

    test('about the file gives the issue of the app check', () {
      for (final use in FileUse.values) {
        const tooLarge = ApiFailure(status: 413, code: ApiCodes.payloadTooLarge);
        expect(uploadIssue(tooLarge, use), use.tooLarge);
        expect(uploadIssue(refusal(422, 'file', 'too_large'), use), use.tooLarge);
        expect(uploadIssue(refusal(422, 'file', 'type'), use), const FieldIssue('type'));
        expect(uploadIssue(refusal(422, 'file', 'empty'), use), const FieldIssue('empty_file'));
        expect(uploadIssue(refusal(422, 'file', 'quota'), use), const FieldIssue('quota'));
      }
    });

    test('about something else gives none', () {
      expect(uploadIssue(refusal(422, 'file', 'brand_new'), FileUse.document), isNull);
      expect(uploadIssue(refusal(422, 'body', 'type'), FileUse.document), isNull);
      expect(uploadIssue(refusal(409, 'file', 'type'), FileUse.document), isNull);
      expect(uploadIssue(const ApiFailure(status: 429, code: ApiCodes.rateLimited), FileUse.document), isNull);
      expect(uploadIssue(const NetworkFailure(), FileUse.document), isNull);
    });
  });

  test('a size is written in bytes, whole KB, then MB with at most one decimal', () {
    expect(formatFileSize(512), '512 B');
    expect(formatFileSize(1023), '1,023 B');
    expect(formatFileSize(1024), '1 KB');
    expect(formatFileSize(1535), '1 KB');
    expect(formatFileSize(1536), '2 KB');
    expect(formatFileSize(340 * 1024), '340 KB');
    expect(formatFileSize(_mib), '1 MB');
    expect(formatFileSize(_mib + _mib ~/ 2), '1.5 MB');
    expect(formatFileSize(2 * _mib), '2 MB');
    expect(formatFileSize(25 * _mib), '25 MB');
  });
}
