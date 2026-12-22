import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';

const _title = 'Delete your personal data?';

/// Says what an erasure means and asks once more. Only the last button answers yes; closing the sheet keeps the data.
Future<bool> confirmErasure(BuildContext context) async =>
    await showSheet<bool>(
      context,
      label: _title,
      builder: (context) => SheetMessage(
        icon: const IconTile(LucideIcons.trash2, tone: Tone.danger, size: 52, iconSize: 26, round: false),
        title: _title,
        text:
            'We erase your name, email and device identifiers. You will not be able to sign in or follow your orders '
            'afterwards. Payment records are kept.\n'
            'Our team carries this out within 30 days and follows up by email.',
        actions: [
          AppButton('Keep my data', onTap: () => Navigator.pop(context, false)),
          AppButton('Yes, request deletion', kind: ButtonKind.danger, onTap: () => Navigator.pop(context, true)),
        ],
      ),
    ) ??
    false;
