import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/files/domain/file_size.dart';
import 'package:imei_hub/features/support/application/new_ticket_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';

/// The files of a new ticket. Each one is uploaded as soon as it is chosen, so that the ticket itself is sent quickly.
class NewTicketFiles extends ConsumerWidget {
  const NewTicketFiles({required this.error, super.key});

  /// Why the ticket was refused because of its files.
  final String? error;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final files = await chooseFiles(context, ref, several: true);
    if (files.isNotEmpty && context.mounted) ref.read(newTicketFilesProvider.notifier).pick(files);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(newTicketFilesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Files', optional: true),
        const SizedBox(height: 7),
        if (files.chips.isNotEmpty) ...[
          RowGroup(
            children: [
              for (final chip in files.chips)
                _FileRow(
                  chip,
                  key: ValueKey(chip.key),
                  onRemove: () => ref.read(newTicketFilesProvider.notifier).remove(chip.key),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        AppButton(
          files.chips.isEmpty ? 'Add a file' : 'Add another file',
          icon: LucideIcons.paperclip,
          kind: ButtonKind.outline,
          small: true,
          onTap: files.activeCount < maxAttachments ? () => unawaited(_add(context, ref)) : null,
        ),
        Remark(
          error:
              error ??
              switch (files.note) {
                final note? => issueText(note.code),
                null => null,
              },
          note: 'PDF, JPG or PNG, up to 5 MB each, $maxAttachments files at most.',
          padding: const EdgeInsets.only(top: 7),
        ),
      ],
    );
  }
}

/// One chosen file, how its upload stands, and a button to take it away.
class _FileRow extends StatelessWidget {
  const _FileRow(this.file, {required this.onRemove, super.key});

  final AttachmentChip file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (icon, tone, words) = switch (file.status) {
      AttachmentUploading(:final sent, :final total) => (
        LucideIcons.upload,
        null,
        total > 0 ? 'Uploading… ${100 * sent ~/ total}%' : 'Uploading…',
      ),
      AttachmentDone() => (LucideIcons.fileText, Tone.success, formatFileSize(file.size)),
      AttachmentRefused(:final issue) => (LucideIcons.circleAlert, Tone.danger, issueText(issue.code)),
      AttachmentFailed(:final failure) => (LucideIcons.circleAlert, Tone.danger, failureText(failure)),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          IconTile(icon, tone: tone, iconSize: 18),
          const SizedBox(width: 12),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppType.bodyStrong),
                  Semantics(
                    liveRegion: tone == Tone.danger,
                    child: Text(
                      words,
                      style: AppType.small.tabular.copyWith(
                        color: tone == Tone.danger ? colors.danger : colors.inkFaint,
                      ),
                    ),
                  ),
                  if (file.status case AttachmentUploading(:final sent, :final total)) ...[
                    const SizedBox(height: 6),
                    _Progress(total > 0 ? sent / total : 0),
                  ],
                ],
              ),
            ),
          ),
          AppIconButton(LucideIcons.x, label: 'Remove ${file.name}', size: 20, color: colors.inkSoft, onTap: onRemove),
        ],
      ),
    );
  }
}

/// How much of a file has arrived.
class _Progress extends StatelessWidget {
  const _Progress(this.part);

  final double part;

  static const _height = 4.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_height / 2),
        child: ColoredBox(
          color: colors.sunken,
          child: AnimatedFractionallySizedBox(
            duration: context.motion(Motion.change),
            curve: Motion.enterCurve,
            alignment: Alignment.centerLeft,
            widthFactor: part.clamp(0, 1),
            child: SizedBox(
              height: _height,
              child: ColoredBox(color: colors.primary),
            ),
          ),
        ),
      ),
    );
  }
}
