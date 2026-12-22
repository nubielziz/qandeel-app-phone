import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/sheet.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// The end of the account page. It asks first.
class AccountSignOut extends StatelessWidget {
  const AccountSignOut({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22),
    child: AppButton(
      'Sign out',
      icon: LucideIcons.logOut,
      kind: ButtonKind.danger,
      style: AppType.bodyStrong,
      onTap: () => showSheet<void>(context, label: 'Sign out', builder: (_) => const _SignOutSheet()),
    ),
  );
}

class _SignOutSheet extends ConsumerStatefulWidget {
  const _SignOutSheet();

  @override
  ConsumerState<_SignOutSheet> createState() => _SignOutSheetState();
}

class _SignOutSheetState extends ConsumerState<_SignOutSheet> {
  bool _busy = false;

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await ref.read(sessionControllerProvider.notifier).signOut();
    if (!mounted) return;
    // The app may have closed every page by now: a second pop would close one more.
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => SheetMessage(
    title: 'Sign out?',
    text: 'Your orders stay in your account. You can sign in again at any time.',
    actions: [
      AppButton('Sign out', icon: LucideIcons.logOut, kind: ButtonKind.danger, busy: _busy, onTap: _signOut),
      AppButton('Stay signed in', kind: ButtonKind.outline, onTap: _busy ? null : () => Navigator.pop(context)),
    ],
  );
}
