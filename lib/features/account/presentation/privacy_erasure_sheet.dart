import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// Says what an erasure means and asks once more. Only the last button answers yes; closing the sheet keeps the data.
Future<bool> confirmErasure(BuildContext context) async =>
    await showSheet<bool>(context, label: _title, builder: (_) => const _ErasureSheet()) ?? false;

const _title = 'Delete your personal data?';

class _ErasureSheet extends StatelessWidget {
  const _ErasureSheet();

  @override
  Widget build(BuildContext context) {
    final soft = AppType.body.copyWith(color: context.colors.inkSoft);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: IconTile(LucideIcons.trash2, tone: Tone.danger, size: 52, iconSize: 26, round: false),
          ),
          const SizedBox(height: 16),
          Semantics(header: true, child: const Text(_title, style: AppType.title)),
          const SizedBox(height: 10),
          Text(
            'We erase your name, email and device identifiers. You will not be able to sign in or follow your orders '
            'afterwards. Payment records are kept.',
            style: soft,
          ),
          const SizedBox(height: 10),
          Text('Our team carries this out within 30 days and follows up by email.', style: soft),
          const SizedBox(height: 20),
          AppButton('Keep my data', onTap: () => Navigator.pop(context, false)),
          const SizedBox(height: 10),
          AppButton('Yes, request deletion', kind: ButtonKind.danger, onTap: () => Navigator.pop(context, true)),
        ],
      ),
    );
  }
}
