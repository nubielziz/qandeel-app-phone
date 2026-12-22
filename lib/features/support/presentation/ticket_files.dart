import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/orbit/orbit.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/files/domain/file_size.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';

/// One file of a message. A tap saves it on the phone: the contract lets no file of a ticket be shown inside the app, also no
/// picture.
class TicketFileRow extends ConsumerWidget {
  const TicketFileRow(this.target, {super.key});

  final TicketFile target;

  /// What was fetched once is saved again without another download.
  Future<void> _save(BuildContext context, WidgetRef ref) {
    final provider = ticketFileProvider(target);
    return downloadAndSave(
      context,
      ref,
      download: () async => switch (ref.read(provider)) {
        ActionDone(:final value) => value,
        _ => await ref.read(provider.notifier).download(),
      },
      failure: () => ref.read(provider).failure,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final file = target.file;
    final busy = ref.watch(ticketFileProvider(target).select((state) => state.isRunning));
    final corners = BorderRadius.circular(12);
    final size = formatFileSize(file.size);
    return Pressable(
      onTap: () => unawaited(_save(context, ref)),
      busy: busy,
      radius: corners,
      label: '${busy ? 'Fetching' : 'Save'} ${file.name}, $size',
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.fromLTRB(12, 7, 14, 7),
        decoration: BoxDecoration(color: colors.sunken, borderRadius: corners),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 22,
              child: LoadingSwap(
                ready: !busy,
                waiting: OrbitSpinner(size: 22, color: colors.accentInk),
                child: AppIcon(
                  file.mimeType.startsWith('image/') ? LucideIcons.image : LucideIcons.fileText,
                  size: 20,
                  color: colors.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.smallStrong.copyWith(color: colors.ink),
                  ),
                  Text(size, style: AppType.caption.copyWith(color: colors.inkFaint)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
