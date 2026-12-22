import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/file_choice.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';

/// Lets the person keep [file] on the phone and offers to open it. The shop's files are never opened from its answer itself.
Future<void> saveFile(BuildContext context, WidgetRef ref, DownloadedFile file) async {
  final notices = NoticeHost.of(context);
  final phone = ref.read(phoneProvider);
  try {
    final saved = await phone.save(file);
    if (saved == null) return;
    notices.done(
      'File saved',
      action: (
        label: 'Open',
        onTap: () async {
          var opened = false;
          try {
            opened = await phone.open(saved);
          } on PlatformException {
            // An app that does not let itself be started is as good as none.
          }
          if (!opened) notices.problem('No app on this phone opens this file.');
        },
      ),
    );
  } on PlatformException {
    notices.problem('The file could not be saved. Check the free space and try again.');
    Haptics.refusal();
  }
}

/// Downloads a file and lets the person keep it, or says why there is none. [missing] is the sentence for a file that is not there.
Future<void> downloadAndSave(
  BuildContext context,
  WidgetRef ref, {
  required Future<DownloadedFile?> Function() download,
  required Failure? Function() failure,
  String missing = 'This file is no longer available.',
}) async {
  final notices = NoticeHost.of(context);
  final file = await download();
  if (!context.mounted) return;
  if (file != null) return saveFile(context, ref, file);
  final reason = failure();
  // Another download of it runs, or nobody waits for this one any more.
  if (reason == null) return;
  notices.problem(reason is ApiFailure && reason.code == ApiCodes.notFound ? missing : failureText(reason));
  Haptics.refusal();
}

/// Copies a text and says so. A [secret] stays out of Android's clipboard preview.
Future<void> copyText(
  BuildContext context,
  WidgetRef ref,
  String text, {
  String done = 'Copied',
  bool secret = false,
}) async {
  final notices = NoticeHost.of(context);
  await (secret ? ref.read(phoneProvider).copySecret(text) : Clipboard.setData(ClipboardData(text: text)));
  notices.done(done);
}

enum _Source { camera, gallery, files }

/// The kinds of files the shop takes as a receipt or an attachment.
const documentKinds = ['application/pdf', 'image/jpeg', 'image/png'];

/// Asks where a file comes from (the camera, the gallery or the files) and brings it. Empty when it was closed.
///
/// An empty [mimeTypes] takes every kind of file.
Future<List<UploadFile>> chooseFiles(
  BuildContext context,
  WidgetRef ref, {
  List<String> mimeTypes = documentKinds,
  bool several = false,
}) async {
  final source = await showSheet<_Source>(
    context,
    label: 'Add a file',
    builder: (context) => SheetMessage(
      title: 'Add a file',
      actions: [
        RowGroup(
          children: [
            LinkRow(
              icon: LucideIcons.camera,
              title: 'Take a photo',
              onTap: () => Navigator.pop(context, _Source.camera),
            ),
            LinkRow(
              icon: LucideIcons.image,
              title: 'Choose a picture',
              onTap: () => Navigator.pop(context, _Source.gallery),
            ),
            LinkRow(
              icon: LucideIcons.fileText,
              title: 'Choose a file',
              onTap: () => Navigator.pop(context, _Source.files),
            ),
          ],
        ),
      ],
    ),
  );
  if (source == null || !context.mounted) return const [];
  final files = await takeFrom(
    context,
    ref,
    (choice) async => switch (source) {
      _Source.camera => [?await choice.takePhoto()],
      _Source.gallery => [?await choice.pickPhoto()],
      _Source.files => await choice.pickFiles(mimeTypes: mimeTypes, several: several),
    },
  );
  return files ?? const [];
}

/// Brings what [choose] takes from the phone. Null when that was closed or failed, and a failure says why and what helps.
Future<T?> takeFrom<T>(BuildContext context, WidgetRef ref, Future<T?> Function(FileChoice choice) choose) async {
  final notices = NoticeHost.of(context);
  final phone = ref.read(phoneProvider);
  try {
    return await choose(ref.read(fileChoiceProvider));
  } on ChoiceFailure catch (failure) {
    switch (failure.problem) {
      case ChoiceProblem.cameraRefused:
        notices.problem('IMEI-HUB may not use the camera.', action: (label: 'Settings', onTap: phone.openSettings));
      case ChoiceProblem.unreadable:
        notices.problem('This file could not be read. Choose another one.');
    }
    Haptics.refusal();
    return null;
  }
}
