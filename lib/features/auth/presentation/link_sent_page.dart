import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/emailed_link.dart';
import 'package:imei_hub/app/ui/common/mail_sent.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/badges.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';

/// What the link that is on its way does. The sentences never say whether the address has an account.
enum LinkKind {
  signIn('If that address can sign in, a link is on its way to ', '. $_ends'),
  password('If an account exists for ', ', a link to choose a new password is on its way. $_ends'),
  signUp(
    'If that address can sign in, a link is on its way to ',
    '. $_ends',
    // This app asked for the link, so only here it finishes the account without a question.
    paste: 'Copy it from the email and paste it here to finish at once. Elsewhere you will be asked to confirm your details.',
  );

  const LinkKind(this._before, this._after, {this.paste = 'Copy it from the email and paste it here.'});

  static const _ends = 'It works once and expires in 1 hour.';

  /// The words around the address.
  final String _before;
  final String _after;

  /// Why the link is pasted into the app.
  final String paste;
}

/// Says that a link was emailed, and takes it back in: a mail app opens it on the website.
class LinkSentPage extends ConsumerWidget {
  const LinkSentPage({required this.kind, required this.email, super.key});

  final LinkKind kind;

  /// The address the link was asked for.
  final String email;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MailSentPage(
    title: 'Check your email',
    before: kind._before,
    address: email,
    after: kind._after,
    other: AppButton('Use a different email', kind: ButtonKind.text, onTap: () => Navigator.maybePop(context)),
    child: Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconTile(LucideIcons.link, tone: Tone.accent, size: 42, iconSize: 21, round: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('The link opened a browser?', style: AppType.bodyStrong),
                    Text(kind.paste, style: AppType.small.copyWith(color: context.colors.inkSoft)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AppButton(
            'Paste the link',
            icon: LucideIcons.clipboardList,
            kind: ButtonKind.outline,
            small: true,
            onTap: () => unawaited(pasteEmailedLink(context, ref)),
          ),
        ],
      ),
    ),
  );
}
