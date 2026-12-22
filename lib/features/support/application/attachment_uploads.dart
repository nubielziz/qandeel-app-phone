import 'dart:async';

import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';

/// Stores one file and answers its id.
typedef SendAttachment = Future<int> Function(
  UploadFile file,
  void Function(int sent, int total) onProgress,
  RequestCancellation cancellation,
);

/// The files of one message: each good one is uploaded as soon as it is picked and kept as a chip.
final class AttachmentUploads {
  AttachmentUploads({required this._send, required this._changed});

  final SendAttachment _send;

  /// Called after every change of [value], with the failure of an upload that just failed.
  final void Function(Failure? failure) _changed;

  Attachments value = const Attachments();

  final _running = <int, RequestCancellation>{};
  int _lastKey = 0;

  void pick(List<UploadFile> files) {
    final plan = planPicks(value.activeCount, files);
    final added = <AttachmentChip>[];
    final uploads = <int, UploadFile>{};
    for (final (index, file) in files.indexed) {
      final refusal = plan.refused[index];
      if (refusal == null && !plan.accepted.contains(index)) continue;
      final key = ++_lastKey;
      added.add(
        AttachmentChip(
          key: key,
          name: file.name,
          size: file.size,
          status: refusal == null ? const AttachmentStatus.uploading() : AttachmentStatus.refused(refusal),
        ),
      );
      if (refusal == null) uploads[key] = file;
    }
    value = Attachments(chips: [...value.chips, ...added], leftOut: plan.leftOut);
    _changed(null);
    for (final MapEntry(:key, value: file) in uploads.entries) {
      unawaited(_upload(key, file));
    }
  }

  /// Takes one chip away and cancels its upload.
  void remove(int key) {
    _running.remove(key)?.cancel();
    value = value.copyWith(chips: [...value.chips.where((chip) => chip.key != key)], leftOut: false);
    _changed(null);
  }

  /// Takes away the chips of a message that was sent, without telling anybody.
  void removeSent(Set<int> keys) {
    value = Attachments(chips: [...value.chips.where((chip) => !keys.contains(chip.key))]);
  }

  /// Cancels every upload and empties the chips, without telling anybody.
  void clear() {
    for (final cancellation in _running.values) {
      cancellation.cancel();
    }
    _running.clear();
    value = const Attachments();
  }

  Future<void> _upload(int key, UploadFile file) async {
    final cancellation = _running[key] = RequestCancellation();
    try {
      final id = await _send(fileToSend(file), (sent, total) {
        if (cancellation.isCancelled) return;
        _set(key, AttachmentStatus.uploading(sent: sent, total: total));
        _changed(null);
      }, cancellation);
      if (cancellation.isCancelled) return;
      _running.remove(key);
      _set(key, AttachmentStatus.done(id));
      _changed(null);
    } on Failure catch (failure) {
      if (cancellation.isCancelled) return;
      _running.remove(key);
      final issue = uploadIssue(failure, FileUse.document);
      _set(key, issue == null ? AttachmentStatus.failed(failure) : AttachmentStatus.refused(issue));
      _changed(failure);
    }
  }

  void _set(int key, AttachmentStatus status) {
    value = value.copyWith(
      chips: [for (final chip in value.chips) chip.key == key ? chip.copyWith(status: status) : chip],
    );
  }
}
