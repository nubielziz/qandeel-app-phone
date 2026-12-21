import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/auth/application/auth_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

import '../../../support/fake_api.dart';
import 'auth_support.dart';

void main() {
  test('a sign-out wins against an account read that started during it', () async {
    final app = await pendingApp(SignInStep.code);
    final code = holds(app, '/client/auth/2fa');
    final logout = holds(app, '/client/auth/logout');
    final me = Completer<FakeReply>();
    app.api.on('GET', '/store/v1/me', (_) => me.future);

    app.watch(signInCodeProvider);
    final running = app.container.read(signInCodeProvider.notifier).submit('123456');
    await pumpEventQueue();
    final signingOut = app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    code.complete(FakeReply(204, null));
    await pumpEventQueue();
    logout.complete(FakeReply(204, null));
    await signingOut;
    me.complete(FakeReply(200, accountOf(AccountFamily.store)));
    await running;

    expect(sessionOf(app), isA<SignedOut>());
  });
}
