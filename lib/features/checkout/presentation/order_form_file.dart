import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/once.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_size.dart';

/// The box for the file of a file service. The file is sent as soon as it is chosen.
class OrderFileBox extends ConsumerWidget {
  const OrderFileBox({
    required this.slot,
    required this.required,
    required this.onStored,
    required this.error,
    required this.attempt,
    super.key,
  });

  final UploadSlot slot;
  final bool required;

  /// The id of the file once the shop has it; null when it was taken away.
  final ValueChanged<int?> onStored;
  final String? error;
  final int attempt;

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final chosen = await chooseFiles(context, ref, mimeTypes: const []);
    if (chosen.isEmpty || !context.mounted) return;
    await ref.read(fileUploadProvider(slot).notifier).upload(chosen.first);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(
      fileUploadProvider(slot).select((upload) => upload is UploadDone ? upload.file.id : null),
      (_, stored) => onStored(stored),
    );
    final upload = ref.watch(fileUploadProvider(slot));
    void remove() => ref.read(fileUploadProvider(slot).notifier).remove();
    final problem = switch (upload) {
      UploadRefused(:final issue) => issueText(issue.code),
      UploadFailed(:final failure) => failureText(failure),
      // The next file may be the right one.
      UploadRunning() => null,
      UploadIdle() || UploadDone() => error,
    };
    return Shake(
      signal: problem == null ? null : (problem, attempt, upload),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel('Input file', optional: !required),
          const SizedBox(height: 7),
          switch (upload) {
            UploadRunning(:final sent, :final total) => _FileRow(
              name: 'Uploading…',
              note: '${(100 * sent / total).floor().clamp(0, 100)}%',
              progress: (sent / total).clamp(0, 1),
              remove: 'Cancel the upload',
              onRemove: remove,
            ),
            UploadDone(:final file) => _FileRow(
              name: file.name,
              note: formatFileSize(file.size),
              remove: 'Remove the file',
              onRemove: remove,
            ),
            _ => SoftButton('Choose a file', icon: LucideIcons.upload, onTap: () => unawaited(_choose(context, ref))),
          },
          Remark(
            error: problem,
            note: upload is UploadIdle ? 'Any kind of file, up to 25 MB.' : null,
            padding: const EdgeInsets.only(top: 7),
          ),
        ],
      ),
    );
  }
}

/// The file on its way, or the one the shop has.
class _FileRow extends StatelessWidget {
  const _FileRow({required this.name, required this.note, required this.remove, required this.onRemove, this.progress});

  final String name;
  final String note;

  /// How much of it was sent, from 0 to 1; null once it is there.
  final double? progress;
  final String remove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
      decoration: BoxDecoration(
        color: colors.over,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.control),
      ),
      child: Row(
        children: [
          AppIcon(LucideIcons.fileText, size: 20, color: colors.inkSoft),
          const SizedBox(width: 12),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppType.bodyStrong),
                  if (progress case final progress?) ...[
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: ColoredBox(
                        color: colors.lineStrong,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: SizedBox(height: 4, child: ColoredBox(color: colors.primary)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(note, style: AppType.small.tabular.copyWith(color: colors.inkFaint)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          AppIconButton(
            progress == null ? LucideIcons.trash2 : LucideIcons.x,
            label: remove,
            size: 19,
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}
