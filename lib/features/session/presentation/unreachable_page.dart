import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/common/restore_button.dart';
import 'package:imei_hub/app/ui/motion/arrival.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';

/// Says that the stored session could not be read. Nothing is lost: another try brings the account back.
class UnreachablePage extends StatelessWidget {
  const UnreachablePage({required this.failure, required this.onBrowse, super.key});

  final Failure failure;
  final VoidCallback onBrowse;

  /// The title over [failure]: a phone that keeps its secure store closed never asked the shop.
  static String titleOf(Failure failure) =>
      failure is StorageFailure ? 'Your account could not be opened' : 'We cannot reach the shop';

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
                  icon: unreachableIcon(failure),
                  title: titleOf(failure),
                  text: failureText(failure),
                  reference: failureReference(failure),
                  actions: [
                    const RestoreButton(),
                    AppButton('Browse services', onTap: onBrowse, kind: ButtonKind.stageQuiet),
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
