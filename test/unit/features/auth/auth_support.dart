import 'dart:async';

import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

String accountRoute(AccountFamily family) => family == AccountFamily.client ? '/client/auth/me' : '/store/v1/me';

/// The contract's account of this family, changed by [changes].
Map<String, Object?> accountOf(AccountFamily family, [Map<String, Object?> changes = const {}]) => {
  ...contractRoute('GET', accountRoute(family)).example! as Map<String, dynamic>,
  ...changes,
};

/// The answer to reading the account once a session is there.
void readsAccount(TestApp app, AccountFamily family, [Map<String, Object?> changes = const {}]) =>
    app.api.reply('GET', accountRoute(family), accountOf(family, changes));

/// Answers [template] as the API does when it opens a session of [family]: with its cookies.
void opensSession(TestApp app, String template, AccountFamily family, {Object? body}) =>
    app.api.on('POST', template, (_) async {
      await app.storeSession(family);
      return FakeReply(contractRoute('POST', template).successStatus, body, {'x-csrf-token': 'csrf-1'});
    });

/// An app of a visitor, once it has found that no session is stored.
Future<TestApp> visitorApp() async {
  final app = TestApp();
  await app.container.read(sessionControllerProvider.notifier).restore();
  return app;
}

/// An app whose sign-in still asks for one more step.
Future<TestApp> pendingApp(SignInStep step) async {
  final app = await visitorApp();
  await app.storeSession(AccountFamily.store);
  app.container.read(sessionControllerProvider.notifier).pending(step);
  return app;
}

SessionState sessionOf(TestApp app) => app.container.read(sessionControllerProvider);

/// Holds the answer to [template] until the returned completer gets one.
Completer<FakeReply> holds(TestApp app, String template) {
  final answer = Completer<FakeReply>();
  app.api.on('POST', template, (_) => answer.future);
  return answer;
}

/// Signs out while a request is held.
Future<void> signOut(TestApp app) {
  app.api.reply('POST', '/client/auth/logout', null);
  return app.container.read(sessionControllerProvider.notifier).signOut();
}
