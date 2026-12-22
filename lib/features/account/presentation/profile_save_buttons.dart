import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Saves what was changed, or takes it back.
class ProfileSaveButtons extends StatelessWidget {
  const ProfileSaveButtons({
    required this.label,
    required this.changed,
    required this.saving,
    required this.onSave,
    required this.onDiscard,
    super.key,
  });

  final String label;
  final bool changed;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final save = AppButton(label, onTap: changed ? onSave : null, busy: saving);
    final discard = AppButton('Discard', kind: ButtonKind.outline, onTap: saving ? null : onDiscard);
    if (!context.largeText) {
      return Row(
        children: [
          if (changed) ...[Expanded(child: discard), const SizedBox(width: 10)],
          Expanded(key: const ValueKey('save'), child: save),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        save,
        Opening(
          child: changed
              ? Container(width: double.infinity, padding: const EdgeInsets.only(top: 10), child: discard)
              : null,
        ),
      ],
    );
  }
}
