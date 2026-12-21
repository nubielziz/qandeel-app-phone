import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/time/refresh_scheduler.dart';

void main() {
  test('collects wishes and keeps a distance between refreshes', () {
    fakeAsync((time) {
      var runs = 0;
      final scheduler = RefreshScheduler(() => runs++)
        ..request()
        ..request();
      time.elapse(const Duration(milliseconds: 399));
      expect(runs, 0);
      time.elapse(const Duration(milliseconds: 1));
      expect(runs, 1);
      scheduler
        ..request()
        ..request();
      time.elapse(const Duration(milliseconds: 1999));
      expect(runs, 1);
      time.elapse(const Duration(milliseconds: 1));
      expect(runs, 2);
      time.elapse(const Duration(minutes: 1));
      expect(runs, 2);
      scheduler
        ..request()
        ..dispose();
      time.elapse(const Duration(minutes: 1));
      expect(runs, 2);
    });
  });
}
