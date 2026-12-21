import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/files/data/api_files_repository.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/files/domain/files_repository.dart';
import 'package:imei_hub/features/files/domain/stored_file.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:meta/meta.dart';

const _signedOut = ApiFailure(status: 401, code: ApiCodes.unauthorized);

final filesRepositoryProvider = Provider<FilesRepository>((ref) => ApiFilesRepository(ref.watch(apiClientProvider)));

/// How the one file of an upload slot stands. A new file can be chosen unless it is [UploadRunning] or [UploadDone].
@immutable
sealed class UploadState {
  const UploadState();
}

final class UploadIdle extends UploadState {
  const UploadIdle();
}

final class UploadRunning extends UploadState {
  const UploadRunning({required this.sent, required this.total});

  /// Bytes sent of [total]. The request is a little larger than the file alone.
  final int sent;
  final int total;
}

final class UploadDone extends UploadState {
  const UploadDone(this.file);

  final StoredFile file;
}

/// The file does not fit its use: the app's own check, or the API's answer about the file.
final class UploadRefused extends UploadState {
  const UploadRefused(this.issue);

  final FieldIssue issue;
}

final class UploadFailed extends UploadState {
  const UploadFailed(this.failure);

  final Failure failure;
}

/// One place that holds a file: its name there (a screen can have several) and what the file is for.
typedef UploadSlot = ({String name, FileUse use});

/// The upload of one slot.
final class FileUploadController extends Notifier<UploadState> {
  FileUploadController(this.slot);

  final UploadSlot slot;

  /// The upload that may still change the state: cancelled by [remove], another account and the end of the slot.
  RequestCancellation? _running;

  @override
  UploadState build() {
    ref.watch(accountScopeOrNullProvider);
    _running = null;
    ref.onDispose(() => _running?.cancel());
    return const UploadIdle();
  }

  /// Checks [file] and sends it. Does nothing while the slot is uploading or holds a file: [remove] comes first.
  Future<void> upload(UploadFile file) async {
    if (state is UploadRunning || state is UploadDone) return;
    final issue = checkFile(file, slot.use);
    if (issue != null) {
      state = UploadRefused(issue);
      return;
    }
    final scope = ref.read(accountScopeOrNullProvider);
    if (scope == null) {
      state = const UploadFailed(_signedOut);
      return;
    }
    final cancellation = _running = RequestCancellation();
    state = UploadRunning(sent: 0, total: file.size);
    try {
      final stored = await ref
          .read(filesRepositoryProvider)
          .upload(
            scope.family,
            file,
            cancellation: cancellation,
            onProgress: (sent, total) {
              if (!cancellation.isCancelled) state = UploadRunning(sent: sent, total: total);
            },
          );
      if (!cancellation.isCancelled) state = UploadDone(stored);
    } on Failure catch (failure) {
      if (cancellation.isCancelled) return;
      final refusal = uploadIssue(failure, slot.use);
      state = refusal == null ? UploadFailed(failure) : UploadRefused(refusal);
    }
  }

  /// Empties the slot: cancels a running upload and forgets the stored file.
  void remove() {
    _running?.cancel();
    state = const UploadIdle();
  }
}

final fileUploadProvider = NotifierProvider.autoDispose.family<FileUploadController, UploadState, UploadSlot>(
  FileUploadController.new,
);

/// The download of one stored file of a merchant account.
final class FileDownloadController extends ActionNotifier<DownloadedFile> {
  FileDownloadController(this.id);

  final int id;

  /// Cancels the download when the account changes or nobody looks any more.
  late RequestCancellation _cancellation;

  @override
  ActionState<DownloadedFile> build() {
    ref.watch(accountScopeOrNullProvider);
    final cancellation = _cancellation = RequestCancellation();
    ref.onDispose(cancellation.cancel);
    return super.build();
  }

  /// The file, or null when it failed or another download of it runs. A `404` means this account has no such file.
  Future<DownloadedFile?> download() => perform(() async {
    final scope = ref.read(accountScopeOrNullProvider) ?? (throw _signedOut);
    if (!scope.isMerchant) throw const ApiFailure(status: 403, code: ApiCodes.rankNotAllowed);
    return ref.read(filesRepositoryProvider).download(id, cancellation: _cancellation);
  });
}

final fileDownloadProvider = NotifierProvider.autoDispose
    .family<FileDownloadController, ActionState<DownloadedFile>, int>(FileDownloadController.new);
