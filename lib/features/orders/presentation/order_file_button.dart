import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/files.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';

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
        ),
      ),
    );
  }
}
