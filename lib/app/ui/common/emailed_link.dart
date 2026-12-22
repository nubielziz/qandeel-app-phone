import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';

const _noLink = 'This is not a link from our emails. Copy the whole link and try again.';

/// Opens the mail app, and says so when the phone has none.
Future<void> openMailApp(BuildContext context, WidgetRef ref) async {
  final notices = NoticeHost.of(context);
  if (!await ref.read(phoneProvider).openMailApp()) notices.problem('No mail app was found on this phone.');
}

/// Opens the one-time link that was copied from an email, because the mail app itself opens the website.
///
/// The clipboard is read here and nowhere earlier: only after a tap that says so. While it is empty, a sheet takes the link.
Future<void> pasteEmailedLink(BuildContext context, WidgetRef ref) async {
  final links = ref.read(appLinksProvider);
  final routes = Go.of(context);
  final notices = NoticeHost.of(context);
  final copied = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
  // Who tapped twice or went back meanwhile is on another page.
  if (!context.mounted || !(ModalRoute.isCurrentOf(context) ?? false)) return;
  final destination = copied.isEmpty
      ? await showSheet<AppDestination>(context, label: 'Paste the link', builder: (_) => const _LinkSheet())
      : links.fromEmailedLink(copied);
  if (destination != null) {
    notices.clear();
    routes.to(destination);
  } else if (copied.isNotEmpty) {
    notices.problem(_noLink);
    Haptics.refusal();
  }
}

/// Takes a link by hand. It closes with where the link leads.
class _LinkSheet extends ConsumerStatefulWidget {
  const _LinkSheet();

  @override
  ConsumerState<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends ConsumerState<_LinkSheet> {
  final _link = TextEditingController();
  final _focus = FocusNode();
  bool _wrong = false;
  int _attempt = 0;

  @override
  void dispose() {
    _link.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _open() {
    final destination = ref.read(appLinksProvider).fromEmailedLink(_link.text);
    if (destination != null) {
      Navigator.pop(context, destination);
      return;
    }
    setState(() {
      _wrong = true;
      _attempt++;
    });
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => SheetMessage(
    title: 'Paste the link',
    text: 'Nothing is copied yet. Copy the link in the email, then hold the box to paste it.',
    actions: [AppButton('Open the link', onTap: _open)],
    child: AppField(
      label: 'Link from the email',
      hint: 'https://',
      icon: LucideIcons.link,
      controller: _link,
      focus: _focus,
      error: _wrong ? _noLink : null,
      attempt: _attempt,
      keyboard: TextInputType.url,
      action: TextInputAction.go,
      onSubmitted: (_) => _open(),
    ),
  );
}

/// Read before a new link to verify the address is sent. Confirmed by somebody who is not signed in, the link proves the
/// mailbox only: the API then ends the password and the two-step verification.
class LinkWarning extends StatelessWidget {
  const LinkWarning({super.key});

  @override
  Widget build(BuildContext context) => const InfoLine(
    'If you open the link in a browser, sign in there before you confirm, or your password stops working and two-step '
    'verification is turned off.',
  );
}

/// A quiet sentence beside a small sign.
class InfoLine extends StatelessWidget {
  const InfoLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: AppIcon(LucideIcons.info, size: 17, color: context.colors.inkFaint),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Text(text, style: AppType.small.copyWith(color: context.colors.inkSoft)),
      ),
    ],
  );
}
