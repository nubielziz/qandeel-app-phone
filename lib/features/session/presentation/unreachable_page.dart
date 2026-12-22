import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// Says that the stored session could not be read. Nothing is lost: another try brings the account back.
class UnreachablePage extends ConsumerStatefulWidget {
  const UnreachablePage({required this.failure, required this.onBrowse, super.key});

  static const title = 'We cannot reach the shop';

  final Failure failure;
  final VoidCallback onBrowse;

  @override
  ConsumerState<UnreachablePage> createState() => _UnreachablePageState();
}

class _UnreachablePageState extends ConsumerState<UnreachablePage> {
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    await ref.read(sessionControllerProvider.notifier).restore();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => AppPage(
    color: context.colors.stage,
    overDark: true,
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, room) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: room.maxHeight),
            child: Center(
              child: RiseIn(
                child: StageMessage(
                  card: false,
                  icon: LucideIcons.wifiOff,
                  title: UnreachablePage.title,
                  text: failureText(widget.failure),
                  reference: failureReference(widget.failure),
                  actions: [
                    AppButton('Try again', onTap: _retry, busy: _busy, kind: ButtonKind.stage),
                    AppButton('Browse services', onTap: widget.onBrowse, kind: ButtonKind.stageQuiet),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
