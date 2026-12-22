import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';

/// Says whether there is something to save, and why the last save was refused, over the buttons that save or take back.
class ProfileSaveBar extends StatelessWidget {
  const ProfileSaveBar({
    required this.label,
    required this.changed,
    required this.saving,
    required this.refused,
    required this.onSave,
    required this.onDiscard,
    super.key,
  });

  final String label;
  final bool changed;
  final bool saving;
  final Failure? refused;
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final save = AppButton(label, onTap: changed ? onSave : null, busy: saving);
    final discard = AppButton('Discard', kind: ButtonKind.outline, onTap: saving ? null : onDiscard);
    return BottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Over an open keyboard the room belongs to the box that is typed into.
          Visibility(
            visible: MediaQuery.viewInsetsOf(context).bottom == 0,
            maintainState: true,
            child: Column(
              children: [
                Refusal.of(refused, padding: const EdgeInsets.only(bottom: 10)),
                if (refused == null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      changed ? 'Review your changes before saving.' : 'No changes to save.',
                      textAlign: TextAlign.center,
                      style: AppType.small.copyWith(color: changed ? colors.inkSoft : colors.inkFaint),
                    ),
                  ),
              ],
            ),
          ),
          if (context.largeText) ...[
            save,
            Opening(
              child: changed
                  ? Container(width: double.infinity, padding: const EdgeInsets.only(top: 10), child: discard)
                  : null,
            ),
          ] else
            Row(
              children: [
                if (changed) ...[Expanded(child: discard), const SizedBox(width: 10)],
                Expanded(key: const ValueKey('save'), child: save),
              ],
            ),
        ],
      ),
    );
  }
}
