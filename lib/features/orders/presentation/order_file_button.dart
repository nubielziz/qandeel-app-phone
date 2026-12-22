import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';

/// Downloads a file and lets the person keep it, or says why there is none. [missing] is the sentence for a file that is not there.
Future<void> downloadAndSave(
  BuildContext context,
  WidgetRef ref, {
  required Future<DownloadedFile?> Function() download,
  required Failure? Function() failure,
  required String missing,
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

/// The button of a file of a merchant's order: what was sent with it, or what came back.
class OrderFileButton extends ConsumerWidget {
  const OrderFileButton(this.fileId, this.label, {super.key});

  final int fileId;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = fileDownloadProvider(fileId);
    final state = ref.watch(provider);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: AppButton(
        label,
        icon: LucideIcons.fileDown,
        kind: ButtonKind.outline,
        small: true,
        busy: state.isRunning,
        onTap: () => downloadAndSave(
          context,
          ref,
          download: ref.read(provider.notifier).download,
          failure: () => ref.read(provider).failure,
          missing: 'This file is no longer available.',
        ),
      ),
    );
  }
}
