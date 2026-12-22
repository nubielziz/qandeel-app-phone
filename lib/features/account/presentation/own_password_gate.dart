import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/account/presentation/password_page.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// Stands around what belongs to an account. While the account still has a temporary password of the shop's team, all it can do is
/// choose one of its own; afterwards the page that was asked for shows by itself.
class OwnPasswordGate extends ConsumerWidget {
  const OwnPasswordGate({required this.child, super.key}) : tab = null;

  /// A tab keeps its place and leads to the form.
  const OwnPasswordGate.tab(String this.tab, {required this.child, super.key});

  final Widget child;

  /// The title of the tab.
  final String? tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(accountProvider.select((account) => account?.mustChangePassword ?? false))) return child;
    return switch (tab) {
      final title? => _TabMessage(title),
      null => const PasswordPage(temporary: true),
    };
  }
}

class _TabMessage extends StatelessWidget {
  const _TabMessage(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.only(bottom: AppNavigationBar.roomOf(context)),
    children: [
      TabHeader(title),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 0),
        child: StageMessage(
          icon: LucideIcons.keyRound,
          title: PasswordPage.temporaryTitle,
          text: PasswordPage.temporaryText,
          actions: [
            AppButton(
              'Set your password',
              kind: ButtonKind.stage,
              onTap: () => Go.of(context).to(const AppDestination.security()),
            ),
          ],
        ),
      ),
    ],
  );
}
