import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/account/domain/security.dart';
import 'package:imei_hub/features/account/presentation/two_factor_form.dart';
import 'package:imei_hub/features/account/presentation/two_factor_qr.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

/// Two-step verification is off: asks for a new secret as it opens, shows it, and turns the second step on with the first code.
class TwoFactorSetUp extends ConsumerStatefulWidget {
  const TwoFactorSetUp({required this.account, required this.setup, required this.action, super.key});

  final AccountProfile account;

  /// Null until the API gave it.
  final TwoFactorSetup? setup;
  final ActionState<bool> action;

  @override
  ConsumerState<TwoFactorSetUp> createState() => _TwoFactorSetUpState();
}

class _TwoFactorSetUpState extends ConsumerState<TwoFactorSetUp> {
  @override
  void initState() {
    super.initState();
    _beginAfterBuild();
  }

  @override
  void didUpdateWidget(TwoFactorSetUp old) {
    super.didUpdateWidget(old);
    final (before, now) = (old.account, widget.account);
    // What stood in the way was done while this page waited, for example with the link of an email.
    final isFree = (now.isEmailVerified && !before.isEmailVerified) || (now.hasPassword && !before.hasPassword);
    if (isFree && widget.setup == null) _beginAfterBuild();
  }

  /// A provider may not change while the page is built.
  void _beginAfterBuild() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _begin();
  });

  Future<void> _begin() => ref.read(twoFactorProvider.notifier).setUp();

  @override
  Widget build(BuildContext context) {
    final TwoFactorSetUp(:account, :setup, :action) = widget;
    final failure = setup == null ? action.failure : null;
    final possible = account.canUseTwoFactor && failure?.code != 'TWOFA_UNAVAILABLE';
    return TwoFactorForm(
      bar: const TopBar(TwoFactorForm.title),
      button: 'Turn on',
      note: 'Turning it on signs you out of your other devices.',
      busy: setup != null && action.isRunning,
      failure: setup == null ? null : action.failure,
      onSend: (code) => unawaited(ref.read(twoFactorProvider.notifier).enable(code)),
      hasButton: possible && failure == null,
      builder: (context, codeField) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, AppPage.side),
        child: !possible
            ? _NotPossible(account)
            : failure != null
            ? FailureMessage(failure, onRetry: _begin)
            : _steps(context, setup, codeField),
      ),
    );
  }

  Widget _steps(BuildContext context, TwoFactorSetup? setup, Widget codeField) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 16),
        child: Text(
          'Add a second step to protect your account, even if your password leaks.',
          style: AppType.body.copyWith(color: context.colors.inkSoft),
        ),
      ),
      LoadingSwap(
        ready: setup != null,
        waiting: const _Bones(),
        child: setup == null
            ? const SizedBox.shrink()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _AppStep(setup),
                  const SizedBox(height: 14),
                  Surface(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [const _StepTitle(2, 'Type the code it shows'), const SizedBox(height: 12), codeField],
                    ),
                  ),
                ],
              ),
      ),
    ],
  );
}

/// Why this account cannot have a second step yet.
class _NotPossible extends StatelessWidget {
  const _NotPossible(this.account);

  final AccountProfile account;

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.shieldAlert,
    title: 'Not possible yet',
    text: !account.hasPassword
        ? 'It adds a code to password sign-in. Create a password first, then turn it on here.'
        : !account.isEmailVerified
        ? 'Confirm your email address first, then turn it on here.'
        : failureText(const ApiFailure(status: 409, code: 'TWOFA_UNAVAILABLE')),
    actions: [AppButton('Go back', kind: ButtonKind.stage, onTap: () => Navigator.maybePop(context))],
  );
}

/// The number and the name of a step.
class _StepTitle extends StatelessWidget {
  const _StepTitle(this.number, this.title);

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      header: true,
      label: 'Step $number: $title',
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: colors.ink, shape: BoxShape.circle),
            child: Text(
              '$number',
              textScaler: TextScaler.noScaling,
              style: AppType.smallStrong.copyWith(color: colors.page, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: AppType.subheading)),
        ],
      ),
    );
  }
}

/// The first step: the ways to give the secret to an authenticator app.
class _AppStep extends ConsumerStatefulWidget {
  const _AppStep(this.setup);

  final TwoFactorSetup setup;

  @override
  ConsumerState<_AppStep> createState() => _AppStepState();
}

class _AppStepState extends ConsumerState<_AppStep> {
  static const _picture = 114.0;

  late QrCode? _qr = QrCode.read(widget.setup.qrSvg);
  bool _copied = false;

  /// The address that opens an authenticator app with the secret in it, when the API gave one.
  Uri? get _address {
    final address = Uri.tryParse(widget.setup.otpauthUrl);
    return address != null && address.isScheme('otpauth') ? address : null;
  }

  @override
  void didUpdateWidget(_AppStep old) {
    super.didUpdateWidget(old);
    if (old.setup == widget.setup) return;
    _qr = QrCode.read(widget.setup.qrSvg);
    _copied = false;
  }

  Future<void> _open(Uri address) async {
    final notices = NoticeHost.of(context);
    if (await ref.read(externalLauncherProvider).openOutside(address)) return;
    notices.problem('No authenticator app was found on this phone.');
    Haptics.refusal();
  }

  Future<void> _copy() async {
    await ref.read(phoneProvider).copySecret(widget.setup.secret);
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final small = AppType.small.copyWith(color: colors.inkSoft);
    final qr = _qr;
    final picture = qr == null
        ? null
        : Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: QrPicture.ground,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: colors.line, spreadRadius: 1)],
            ),
            child: QrPicture(qr, size: _picture),
          );
    final key = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          qr == null ? 'Type this key into the app' : 'Scan the QR code, or type this key into the app',
          style: small,
        ),
        const SizedBox(height: 7),
        _Secret(widget.setup.secret),
        const SizedBox(height: 9),
        // Only a node with words of its own is read out, so the button itself is live.
        MergeSemantics(
          child: Semantics(
            liveRegion: _copied,
            child: SoftButton(
              _copied ? 'Copied' : 'Copy',
              icon: _copied ? LucideIcons.check : LucideIcons.copy,
              compact: true,
              onTap: _copy,
            ),
          ),
        ),
      ],
    );
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StepTitle(1, 'Add the account to your app'),
          const SizedBox(height: 8),
          Text('Google Authenticator, Microsoft Authenticator, Authy, 1Password and others.', style: small),
          const SizedBox(height: 14),
          if (_address case final address?) ...[
            AppButton(
              'Open in authenticator app',
              icon: LucideIcons.keyRound,
              kind: ButtonKind.outline,
              height: 50,
              onTap: () => _open(address),
            ),
            const SizedBox(height: 16),
          ],
          Container(
            padding: const EdgeInsets.only(top: 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.line)),
            ),
            child: Flex(
              direction: context.largeText ? Axis.vertical : Axis.horizontal,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                ?picture,
                if (context.largeText) key else Expanded(child: key),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The key in groups of four letters, two in a line, so that it can be read off and typed.
class _Secret extends StatelessWidget {
  const _Secret(this.secret);

  static const _group = 4;
  static const _line = 2 * _group;

  final String secret;

  static List<String> _cut(String text, int length) => [
    for (var from = 0; from < text.length; from += length) text.substring(from, math.min(from + length, text.length)),
  ];

  @override
  Widget build(BuildContext context) => Text(
    [for (final line in _cut(secret, _line)) _cut(line, _group).join(' ')].join('\n'),
    semanticsLabel: 'Key: ${secret.split('').join(' ')}',
    // Wide, so that no letter is taken for a part of the next one.
    style: AppType.button.copyWith(letterSpacing: 0.8),
  );
}

/// The shape of both steps while the secret is made.
class _Bones extends StatelessWidget {
  const _Bones();

  static Widget _title(double width) => SizedBox(
    height: 26,
    child: Row(
      children: [
        const Bone(width: 26, height: 26),
        const SizedBox(width: 10),
        Bone(width: width, height: 14),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Preparing the set-up',
    child: Column(
      children: [
        Surface(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(210),
              const SizedBox(height: 13),
              const Bone(),
              const SizedBox(height: 8),
              const Bone(width: 150),
              const SizedBox(height: 18),
              const Bone(height: 50, radius: 16),
              const SizedBox(height: 32),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Bone(width: 132, height: 132, radius: 16),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: 4),
                        Bone(),
                        SizedBox(height: 8),
                        Bone(width: 90),
                        SizedBox(height: 14),
                        Bone(width: 104, height: 14),
                        SizedBox(height: 8),
                        Bone(width: 104, height: 14),
                        SizedBox(height: 8),
                        Bone(width: 104, height: 14),
                        SizedBox(height: 8),
                        Bone(width: 104, height: 14),
                        SizedBox(height: 14),
                        Bone(width: 86, height: 48, radius: 13),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Surface(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(180),
              const SizedBox(height: 16),
              const Bone(width: 76),
              const SizedBox(height: 12),
              Row(
                spacing: 8,
                children: [for (var place = 0; place < 6; place++) const Expanded(child: Bone(height: 56, radius: 14))],
              ),
              const SizedBox(height: 12),
              const Bone(width: 200),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ],
    ),
  );
}
