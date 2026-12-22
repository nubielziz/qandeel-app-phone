import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/session/account_scope.dart';
import 'package:imei_hub/features/session/data/api_session_repository.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';
import 'package:imei_hub/features/session/domain/session_repository.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

final sessionRepositoryProvider = Provider<SessionRepository>(
  (ref) => ApiSessionRepository(ref.watch(apiClientProvider), ref.watch(sessionCookiesProvider)),
);

/// Who is signed in, for the whole app. Sign-in flows report their steps here; nobody else writes the session.
final class SessionController extends Notifier<SessionState> {
  SessionRepository get _repository => ref.read(sessionRepositoryProvider);

  /// Grows with every change of the session, so an answer that belongs to an older one is dropped.
  int _epoch = 0;

  /// The calls of [reloadAccount] so far, and the last one whose answer was taken: an earlier call that is answered later says
  /// nothing new.
  int _reloads = 0;
  int _answeredReload = 0;
  Future<void>? _restoring;
  Future<void>? _leaving;

  /// While the person's own sign-out is on its way, a refusal of the ended session is no news.
  bool _signingOut = false;

  /// The last profile change that was asked for.
  Future<void> _lastUpdate = Future.value();

  @override
  SessionState build() {
    final subscription = ref.watch(sessionSignalsProvider).ended.listen(_ended);
    ref
      ..onDispose(subscription.cancel)
      // The person can have switched the network on meanwhile.
      ..listen(appActiveProvider, (_, active) {
        if (active && state is SessionUnreachable) unawaited(restore());
      });
    unawaited(Future.microtask(restore));
    return const SessionRestoring();
  }

  /// Reads the stored session: at the start of the app, and as "try again" while it is unreachable (a return to the app tries
  /// by itself).
  ///
  /// Two calls at the same time share one read.
  Future<void> restore() => _restoring ??= _load().whenComplete(() => _restoring = null);

  /// One more step is open after a sign-in answer.
  void pending(SignInStep step) {
    _epoch++;
    state = SignInPending(step);
  }

  /// The API opened a full session (or replaced it, with a new rank too): reads the account and its family again. Throws the
  /// `Failure` when it cannot be read; the state is then [SessionUnreachable].
  Future<AccountProfile> opened() async {
    final account = await _load();
    if (account != null) return account;
    throw switch (state) {
      SessionUnreachable(:final failure) || SignedOut(endedBy: final failure?) => failure,
      _ => const ApiFailure(status: 401, code: ApiCodes.unauthorized),
    };
  }

  /// Saves changes of the signed-in account's profile and shows its new version. Throws a `Failure`.
  ///
  /// One change at a time: each answers the whole account, so a late answer to an older change would undo a newer one. When the
  /// answer is lost the account is read again: with the changes in it they were saved.
  Future<AccountProfile> updateProfile(ProfileChanges changes) {
    final owner = _account?.id;
    final update = _lastUpdate.then((_) async {
      final account = _account;
      if (account == null || account.id != owner) throw const CancelledFailure();
      final AccountProfile updated;
      try {
        updated = await _repository.updateProfile(account.family, changes);
      } on Failure catch (failure) {
        if (!failure.isOutcomeUnknown || !ref.mounted) rethrow;
        await reloadAccount();
        if (_account case final now? when ref.mounted && now.id == owner && changes.areIn(now)) return now;
        rethrow;
      }
      if (ref.mounted) profileChanged(updated);
      return updated;
    });
    _lastUpdate = update.then((_) {}, onError: (_) {});
    return update;
  }

  /// A call answered with the account's new version.
  void profileChanged(AccountProfile account) {
    if (_account?.id != account.id) return;
    // A read that started before the change would bring the old profile back.
    _epoch++;
    state = SignedIn(account);
  }

  /// Reads the account again: after a change that answers nothing, and when it can have changed elsewhere (its rank, its name).
  /// What is known stays when that fails. Returns why it failed, or null. Does nothing while nobody is signed in.
  Future<Failure?> reloadAccount() async {
    if (_account == null) return null;
    final epoch = _epoch;
    final reload = ++_reloads;
    try {
      final account = await _repository.currentAccount();
      if (!ref.mounted || epoch != _epoch || reload < _answeredReload) return null;
      _answeredReload = reload;
      if (account != _account) state = account == null ? const SignedOut() : SignedIn(account);
      return null;
    } on Failure catch (failure) {
      return failure;
    }
  }

  /// Ends the session on this device and at the server. Two calls at the same time are one: a late second one would end the
  /// next session.
  Future<void> signOut() => _leaving ??= _signOut().whenComplete(() => _leaving = null);

  Future<void> _signOut() async {
    _epoch++;
    _signingOut = true;
    try {
      await _repository.signOut();
    } finally {
      _signingOut = false;
      // Also outdates a read that started while the server was being told.
      _epoch++;
      if (ref.mounted) state = const SignedOut();
    }
  }

  AccountProfile? get _account => switch (state) {
    SignedIn(:final account) => account,
    _ => null,
  };

  Future<AccountProfile?> _load() async {
    final epoch = ++_epoch;
    try {
      final account = await _repository.currentAccount();
      if (!ref.mounted || epoch != _epoch) return account;
      state = account == null ? const SignedOut() : SignedIn(account);
      return account;
    } on Failure catch (failure) {
      if (ref.mounted && epoch == _epoch) state = SessionUnreachable(failure);
      return null;
    }
  }

  void _ended(Failure reason) {
    if (_signingOut) return;
    _epoch++;
    state = SignedOut(endedBy: reason);
    unawaited(_repository.forget());
  }
}

final sessionControllerProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);

/// The signed-in account, or null.
final accountProvider = Provider<AccountProfile?>(
  (ref) => switch (ref.watch(sessionControllerProvider)) {
    SignedIn(:final account) => account,
    _ => null,
  },
);

/// Whose private data may be on screen, or null. It changes only when the account or its family does.
final accountScopeOrNullProvider = Provider<AccountScope?>((ref) => ref.watch(accountProvider)?.scope);

/// Whether nobody is signed in for sure: false while the stored session is being looked for and in the middle of a sign-in.
final signedOutProvider = Provider<bool>((ref) => ref.watch(sessionControllerProvider) is SignedOut);

extension AccountScopeRef on Ref {
  /// The scope of a private controller: call it first in `build`, so the controller starts again when the account or its family
  /// changes. Throws `UNAUTHORIZED` while nobody is signed in.
  AccountScope watchAccountScope() => watch(accountScopeOrNullProvider) ?? (throw _signedOut);

  /// [watchAccountScope] for what only one [family] has: the other one gets a refusal, and no request is sent.
  AccountScope watchFamily(AccountFamily family) {
    final scope = watchAccountScope();
    return scope.family == family ? scope : throw _otherFamily;
  }

  /// The check of [watchFamily] for an action that starts now.
  AccountScope requireFamily(AccountFamily family) {
    final scope = read(accountScopeOrNullProvider) ?? (throw _signedOut);
    return scope.family == family ? scope : throw _otherFamily;
  }

  static const _signedOut = ApiFailure(status: 401, code: ApiCodes.unauthorized);
  static const _otherFamily = ApiFailure(status: 403, code: ApiCodes.rankNotAllowed);
}
