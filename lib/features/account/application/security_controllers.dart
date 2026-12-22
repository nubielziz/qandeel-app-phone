import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/state/build_life.dart';
import 'package:imei_hub/features/account/application/account_providers.dart';
import 'package:imei_hub/features/account/domain/account_repository.dart';
import 'package:imei_hub/features/account/domain/field_codes.dart';
import 'package:imei_hub/features/account/domain/security.dart';
import 'package:imei_hub/features/session/application/account_action.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:meta/meta.dart';

/// Changing the password of an account that has one. Nothing of what was typed is kept.
final class PasswordChangeController extends AccountActionNotifier<void> {
  Future<void> change({required String current, required String next, required String confirmation}) =>
      perform(() async {
        final problems = passwordProblems(current: current, next: next, confirmation: confirmation);
        if (problems.isNotEmpty) throw refusedForm(problems);
        final (account, repository) = accountCall(ref);
        final reload = ref.read(accountReloadProvider);
        try {
          await repository.changePassword(current: current, next: next);
        } on Failure catch (failure) {
          final isConflict = failure is ApiFailure && failure.status == 409;
          if (!isConflict && !failure.isOutcomeUnknown) rethrow;
          final now = await reload(account.scope);
          // The account has no password after all: the copy on screen was old.
          if (isConflict) throw ApiFailure(status: 409, code: 'PASSWORD_NOT_SET', requestId: failure.requestId);
          // Only a temporary password tells whether it was replaced: the account no longer asks for another one.
          if (!account.mustChangePassword || (now?.mustChangePassword ?? true)) rethrow;
          return;
        }
        await reload(account.scope);
      });
}

final passwordChangeProvider = NotifierProvider.autoDispose<PasswordChangeController, ActionState<void>>(
  PasswordChangeController.new,
);

/// Where turning two-step sign-in on or off stands. Whether it is on is the account's `twoFactorEnabled`.
@immutable
final class TwoFactorState {
  const TwoFactorState({this.setup, this.action = const ActionIdle()});

  /// What to add to the authenticator app while a code is awaited. Gone once it is confirmed or cancelled.
  final TwoFactorSetup? setup;

  /// The call that runs or ran last. Done holds whether two-step sign-in is now on.
  final ActionState<bool> action;
}

/// Two-step sign-in: set up, confirm with a code, turn off with a code.
final class TwoFactorController extends Notifier<TwoFactorState> with BuildLife<TwoFactorState> {
  /// Grows with every cancel: the answer to a step that was given up never lands.
  int _cancelled = 0;

  @override
  TwoFactorState build() {
    ref.watch(accountScopeOrNullProvider);
    return const TwoFactorState();
  }

  /// Asks for a new secret; two-step sign-in stays off until [enable] confirms it.
  Future<void> setUp() => _run((repository, _) async => TwoFactorState(setup: await repository.setupTwoFactor()));

  Future<void> enable(String code) => _confirm(code, on: true);

  Future<void> disable(String code) => _confirm(code, on: false);

  /// Forgets the secret, the last result and whatever still runs.
  void cancel() {
    _cancelled++;
    state = const TwoFactorState();
  }

  Future<void> _confirm(String typed, {required bool on}) => _run((repository, readAgain) async {
    final code = normalizeCode(typed);
    if (checkCode(code) case final issue?) throw refusedForm({'code': issue});
    try {
      await (on ? repository.enableTwoFactor(code) : repository.disableTwoFactor(code));
    } on Failure catch (failure) {
      // Nobody knows whether the code did its work: the account tells.
      if (!failure.isOutcomeUnknown || (await readAgain())?.twoFactorEnabled != on) rethrow;
    }
    return TwoFactorState(action: ActionDone(on));
  });

  Future<void> _run(
    Future<TwoFactorState> Function(AccountRepository repository, Future<AccountProfile?> Function() readAgain) call,
  ) async {
    if (state.action.isRunning) return;
    final ref = this.ref;
    final account = ref.read(accountProvider);
    if (account == null || !account.canUseTwoFactor) return;
    final cancelled = _cancelled;
    bool isWanted() => !isOver(ref) && cancelled == _cancelled;
    final reload = ref.read(accountReloadProvider);
    final repository = ref.read(accountRepositoryProvider(account.family));
    final setup = state.setup;
    state = TwoFactorState(setup: setup, action: const ActionRunning());
    try {
      final next = await call(repository, () => reload(account.scope));
      final enabled = switch (next.action) {
        ActionDone(:final value) => value,
        _ => null,
      };
      if (enabled != null) _show(ref, account, enabled: enabled);
      if (isWanted()) state = next;
      if (enabled != null) await reload(account.scope);
    } on ApiFailure catch (failure) {
      // Another device was faster: the server says how it is now.
      final enabled = switch (failure.code) {
        'TWOFA_ALREADY_ENABLED' => true,
        'TWOFA_NOT_ENABLED' => false,
        _ => null,
      };
      final isConflict = failure.code == ApiCodes.conflict;
      if (enabled != null) _show(ref, account, enabled: enabled);
      if (isWanted()) {
        state = TwoFactorState(
          setup: enabled != null || isConflict ? null : setup,
          action: ActionFailed(
            isConflict
                // The address is not confirmed, or there is no password.
                ? ApiFailure(status: failure.status, code: 'TWOFA_UNAVAILABLE', requestId: failure.requestId)
                : recoded(failure, (field) => field.field == 'code' ? 'wrong_code' : field.code),
          ),
        );
      }
      if (enabled != null || isConflict) await reload(account.scope);
    } on Failure catch (failure) {
      if (isWanted()) state = TwoFactorState(setup: setup, action: ActionFailed(failure));
    }
  }

  /// Turns the switch of the account on screen at once, ahead of the read that follows.
  void _show(Ref ref, AccountProfile account, {required bool enabled}) {
    if (!ref.mounted) return;
    final current = ref.read(accountProvider);
    if (current == null || current.id != account.id) return;
    ref.read(sessionControllerProvider.notifier).profileChanged(current.copyWith(twoFactorEnabled: enabled));
  }
}

final twoFactorProvider = NotifierProvider.autoDispose<TwoFactorController, TwoFactorState>(TwoFactorController.new);
