import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The sign over the reason why a stored session cannot be read: the phone keeps its store closed, or the shop was not reached.
LucideIcon unreachableIcon(Failure failure) => failure is StorageFailure ? LucideIcons.lock : LucideIcons.wifiOff;

/// Reads a session again that is stored on the phone but could not be read. Nothing is lost, so nobody has to sign in again.
class RestoreButton extends ConsumerStatefulWidget {
  const RestoreButton({super.key, this.small = false});

  final bool small;

  @override
  ConsumerState<RestoreButton> createState() => _RestoreButtonState();
}

class _RestoreButtonState extends ConsumerState<RestoreButton> {
  bool _busy = false;

  Future<void> _restore() async {
    setState(() => _busy = true);
    await ref.read(sessionControllerProvider.notifier).restore();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) =>
      AppButton('Try again', kind: ButtonKind.stage, small: widget.small, busy: _busy, onTap: _restore);
}
