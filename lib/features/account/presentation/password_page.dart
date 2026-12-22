import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/motion.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/account/presentation/security_cards.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Changes the password. An account that has none yet is led to the email that sets one.
class PasswordPage extends ConsumerStatefulWidget {
  const PasswordPage({super.key, this.temporary = false});

  /// Whether the account has a temporary password of the shop's team, which it has to change before anything else.
  final bool temporary;

  static const temporaryTitle = 'Choose a new password';
  static const temporaryText = 'Support gave you a temporary password. Set your own to keep using your account.';

  @override
  ConsumerState<PasswordPage> createState() => _PasswordPageState();
}

/// The boxes in the order they are drawn, by the names the shop gives them in a refusal.
enum _Box {
  current('currentPassword', 'Current password', AutofillHints.password),
  next('newPassword', 'New password', AutofillHints.newPassword),
  again('confirm', 'Confirm new password', AutofillHints.newPassword);

  const _Box(this.field, this.label, this.hint);

  final String field;
  final String label;
  final String hint;
}

class _PasswordPageState extends ConsumerState<PasswordPage> {
  final _typed = {for (final box in _Box.values) box: TextEditingController()};
  final _focus = {for (final box in _Box.values) box: FocusNode()};
  int _attempt = 0;

  /// Typed into since the last answer: what it said about these boxes is old.
  final _edited = <_Box>{};

  @override
  void dispose() {
    for (final box in _Box.values) {
      _typed[box]!.dispose();
      _focus[box]!.dispose();
    }
    super.dispose();
  }

  String _text(_Box box) => _typed[box]!.text;

  _Rules get _rules => _Rules(current: _text(_Box.current), next: _text(_Box.next), again: _text(_Box.again));

  /// The keyboard's "done" comes here too, before every rule is met.
  Future<void> _change() async {
    if (!_rules.isGood) return _focus[_Box.next]!.requestFocus();
    final change = ref.read(passwordChangeProvider.notifier);
    await change.change(current: _text(_Box.current), next: _text(_Box.next), confirmation: _text(_Box.again));
    if (!mounted) return;
    switch (ref.read(passwordChangeProvider)) {
      case ActionDone():
        // The phone may keep the new password now, while the boxes still hold it.
        TextInput.finishAutofillContext();
        FocusScope.of(context).unfocus();
        setState(() {
          for (final box in _Box.values) {
            _typed[box]!.clear();
          }
        });
        change.reset();
        Haptics.success();
        NoticeHost.of(context).done('Password changed. You were signed out on your other devices.');
      case ActionFailed(:final failure):
        final wrong = _wrong(failure);
        setState(() {
          _attempt++;
          _edited.clear();
        });
        // The first wrong box, or none: without the keyboard there is room to read the refusal.
        final first = _Box.values.where(wrong.containsKey).firstOrNull;
        first == null ? FocusScope.of(context).unfocus() : _focus[first]!.requestFocus();
      case ActionIdle() || ActionRunning():
    }
  }

  void _typedInto(_Box box) => setState(() {
    _edited.add(box);
    // Whether the two new passwords match changes with either of them.
    if (box == _Box.next) _edited.add(_Box.again);
  });

  static Map<_Box, String> _wrong(Failure? failure) {
    final fields = switch (failure) {
      ApiFailure(:final fields) || ValidationFailure(:final fields) => fields,
      _ => const <FieldFailure>[],
    };
    return {
      for (final box in _Box.values)
        if (fields.where((field) => field.field == box.field).firstOrNull case final field?) box: fieldText(field),
    };
  }

  @override
  Widget build(BuildContext context) {
    final hasPassword = ref.watch(accountProvider.select((account) => account?.hasPassword));
    final state = ref.watch(passwordChangeProvider);
    final wrong = _wrong(state.failure);
    final rules = _rules;
    return AppPage(
      bar: const TopBar('Password'),
      bottom: hasPassword ?? false
          ? BottomBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _refusal(wrong.isEmpty ? state.failure : null),
                  AppButton(
                    'Change password',
                    busy: state.isRunning,
                    onTap: rules.areMet && _text(_Box.current).isNotEmpty ? _change : null,
                  ),
                ],
              ),
            )
          : null,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, MediaQuery.paddingOf(context).bottom + 24),
        child: switch (hasPassword) {
          null => const SizedBox.shrink(),
          false => const NoPasswordCard(),
          true => _form(context, wrong, rules),
        },
      ),
    );
  }

  /// Why the whole form was refused. Over an open keyboard the room belongs to the box that is typed into.
  Widget _refusal(Failure? failure) => ListenableBuilder(
    listenable: Listenable.merge(_focus.values),
    builder: (context, refusal) => Visibility(
      visible: MediaQuery.viewInsetsOf(context).bottom == 0 || !_focus.values.any((focus) => focus.hasFocus),
      maintainState: true,
      child: refusal!,
    ),
    child: Refusal.of(failure, padding: const EdgeInsets.only(bottom: 12)),
  );

  Widget _form(BuildContext context, Map<_Box, String> wrong, _Rules rules) => AutofillGroup(
    // Leaving without a change keeps nothing.
    onDisposeAction: AutofillContextAction.cancel,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: widget.temporary
              ? const _TemporaryNote()
              : Text(
                  'Change your password. You will be signed out on your other devices.',
                  style: AppType.body.copyWith(color: context.colors.inkSoft),
                ),
        ),
        const SizedBox(height: 18),
        for (final box in _Box.values) ...[
          AppField(
            label: box.label,
            controller: _typed[box]!,
            focus: _focus[box],
            error: _edited.contains(box) ? null : wrong[box],
            attempt: _attempt,
            secret: true,
            autofill: [box.hint],
            action: box == _Box.again ? TextInputAction.done : TextInputAction.next,
            onChanged: (_) => _typedInto(box),
            // By itself "next" would stop at the eye behind the box.
            onSubmitted: (_) => switch (box) {
              _Box.current => _focus[_Box.next]!.requestFocus(),
              _Box.next => _focus[_Box.again]!.requestFocus(),
              _Box.again => unawaited(_change()),
            },
          ),
          SizedBox(height: box == _Box.again ? 18 : 16),
        ],
        _RuleCard(rules),
      ],
    ),
  );
}

/// Why the form stands in place of the page that was asked for.
class _TemporaryNote extends StatelessWidget {
  const _TemporaryNote();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: colors.warningSoft, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: AppIcon(LucideIcons.keyRound, size: 18, color: colors.warning),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(PasswordPage.temporaryTitle, style: AppType.smallStrong.copyWith(color: colors.warning)),
                  const SizedBox(height: 2),
                  Text(PasswordPage.temporaryText, style: AppType.small.copyWith(color: colors.inkSoft)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How far the new password meets what the shop asks for. The shop decides in the end: it also refuses common words.
final class _Rules {
  _Rules({required String current, required String next, required String again})
    : isLong = next.runes.length >= 10 && next.runes.length <= 128,
      isVaried = next.runes.toSet().length >= 5,
      isNew = next.isNotEmpty && next != current,
      isRepeated = next.isNotEmpty && next == again;

  final bool isLong;
  final bool isVaried;
  final bool isNew;
  final bool isRepeated;

  /// The new password itself, whatever the other boxes say.
  bool get isGood => isLong && isVaried && isNew;
  bool get areMet => isGood && isRepeated;
}

class _RuleCard extends StatelessWidget {
  const _RuleCard(this.rules);

  final _Rules rules;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Surface(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Rule('10 to 128 characters', met: rules.isLong),
          _Rule('At least 5 different characters', met: rules.isVaried),
          _Rule('Not your current password', met: rules.isNew),
          _Rule('The two new passwords match', met: rules.isRepeated),
          const SizedBox(height: 8),
          ColoredBox(color: colors.line, child: const SizedBox(height: 1)),
          const SizedBox(height: 10),
          Text(
            'Avoid common words, number sequences and parts of your name or email.',
            style: AppType.small.copyWith(color: colors.inkSoft),
          ),
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.sentence, {required this.met});

  final String sentence;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      label: met ? '$sentence, done' : '$sentence, not yet',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 30),
        // Keeps the rules apart when a large text takes two lines.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              AnimatedSwitcher(
                duration: context.motion(Motion.change),
                child: met
                    ? AppIcon(
                        LucideIcons.circleCheck,
                        key: const ValueKey(true),
                        size: 18,
                        stroke: 2.4,
                        color: colors.success,
                      )
                    : AppIcon(LucideIcons.circleDashed, key: const ValueKey(false), size: 18, color: colors.inkFaint),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(sentence, style: AppType.small)),
            ],
          ),
        ),
      ),
    );
  }
}
