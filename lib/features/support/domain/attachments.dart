import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';

part 'attachments.freezed.dart';

/// The most files of one message.
const maxAttachments = 5;

/// How the upload of one chosen file stands.
@freezed
sealed class AttachmentStatus with _$AttachmentStatus {
  const factory AttachmentStatus.uploading({@Default(0) int sent, @Default(0) int total}) = AttachmentUploading;
  const factory AttachmentStatus.done(int fileId) = AttachmentDone;

  /// The file itself does not fit: the app's own check, or the API's answer about it.
  const factory AttachmentStatus.refused(FieldIssue issue) = AttachmentRefused;
  const factory AttachmentStatus.failed(Failure failure) = AttachmentFailed;
}

/// One chosen file of a message; [key] names it while the message is written.
@freezed
sealed class AttachmentChip with _$AttachmentChip {
  const AttachmentChip._();

  const factory AttachmentChip({
    required int key,
    required String name,
    required int size,
    required AttachmentStatus status,
  }) = _AttachmentChip;

  /// Takes one of the [maxAttachments] places: it is uploading or uploaded.
  bool get isActive => status is AttachmentUploading || status is AttachmentDone;
}

/// The files of the message being written.
@freezed
sealed class Attachments with _$Attachments {
  const Attachments._();

  const factory Attachments({
    /// In the order they were picked.
    @Default(<AttachmentChip>[]) List<AttachmentChip> chips,

    /// The last pick had more good files than there was room for.
    @Default(false) bool leftOut,
  }) = _Attachments;

  int get activeCount => chips.where((chip) => chip.isActive).length;
  bool get isUploading => chips.any((chip) => chip.status is AttachmentUploading);

  /// The uploaded files, in the order they were picked: what a message carries.
  List<int> get fileIds => [
    for (final chip in chips)
      if (chip.status case AttachmentDone(:final fileId)) fileId,
  ];

  /// What to say about files that were left out, or null.
  FieldIssue? get note => leftOut ? const FieldIssue('attachment_limit') : null;
}

/// What to do with the files of one pick while [activeCount] places are taken: [accepted] are uploaded and [refused] become
/// chips with their reason, both by their place in [files]. Good files beyond the room are [leftOut].
({List<int> accepted, Map<int, FieldIssue> refused, bool leftOut}) planPicks(int activeCount, List<UploadFile> files) {
  final accepted = <int>[];
  final refused = <int, FieldIssue>{};
  var leftOut = false;
  for (final (index, file) in files.indexed) {
    final issue = checkFile(file, FileUse.document);
    if (issue != null) {
      refused[index] = issue;
    } else if (activeCount + accepted.length < maxAttachments) {
      accepted.add(index);
    } else {
      leftOut = true;
    }
  }
  return (accepted: accepted, refused: refused, leftOut: leftOut);
}
