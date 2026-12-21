import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/core/validation/imei.dart';

void main() {
  const arabic = '\u0664\u0669\u0660\u0661\u0665\u0664\u0662\u0660\u0663\u0662\u0663\u0667\u0665\u0661\u0668';
  const persian = '\u06F4\u06F9\u06F0\u06F1\u06F5\u06F4\u06F2\u06F0\u06F3\u06F2\u06F3\u06F7\u06F5\u06F1\u06F8';

  test('normalizes like the API: spaces and dashes out, Latin digits', () {
    for (final typed in ['49-015420 323751 8', arabic, persian]) {
      expect(normalizeImei(typed), '490154203237518', reason: typed);
      expect(isValidImei(typed), isTrue, reason: typed);
    }
  });

  test('names the length first, then the check digit', () {
    expect(checkImei('4901 5420-3237 518'), isNull);
    for (final typed in ['', '49015420323751', '49015420323751x', '4901542032375180']) {
      expect(checkImei(typed), const FieldIssue('imei_length'), reason: typed);
    }
    expect(checkImei('490154203237519'), const FieldIssue('imei_checksum'));
    expect(isValidImei('490154203237519'), isFalse);
  });

  test('masks all but the last four digits', () {
    expect(maskImei('490154203237518'), '•••••••••••7518');
    expect(maskImei('4901 5420-3237 518'), '•••••••••••7518');
    expect(maskImei(arabic), '•••••••••••7518');
    expect(maskImei('4901'), '4901');
    expect(maskImei(''), '');
  });
}
