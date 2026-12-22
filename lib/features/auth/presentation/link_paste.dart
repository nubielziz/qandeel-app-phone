import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/links/app_destination.dart';

const _noLink = 'This is not a link from our emails. Copy the whole link and try again.';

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
