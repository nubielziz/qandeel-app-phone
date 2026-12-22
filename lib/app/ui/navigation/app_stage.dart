import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';

/// The big areas of the app. The session decides which one is on screen; every other page opens over it.
sealed class AppStage {
  const AppStage();
}

/// The logo, until its ring is drawn and the session is known.
final class LaunchStage extends AppStage {
  const LaunchStage();
}

final class WelcomeStage extends AppStage {
  const WelcomeStage();
}

/// The tabs, for an account or for a visitor who looks around.
final class ShopStage extends AppStage {
  const ShopStage();
}

final class UnreachableStage extends AppStage {
  const UnreachableStage(this.failure);

  final Failure failure;
}

/// What the person did at the start, beside the session: saw the launch mark, and chose to look around without an account.
final class Entrance extends Notifier<({bool drawn, bool browsing})> {
  @override
  ({bool drawn, bool browsing}) build() {
    // Whoever signs out or loses the session starts at the Welcome page again.
    ref.listen(sessionControllerProvider, (_, session) {
      if (session is SignedIn) state = (drawn: state.drawn, browsing: false);
    });
    return (drawn: false, browsing: false);
  }

  void drawn() => state = (drawn: true, browsing: state.browsing);

  void browse() => state = (drawn: true, browsing: true);
}

final entranceProvider = NotifierProvider<Entrance, ({bool drawn, bool browsing})>(Entrance.new);

final appStageProvider = Provider<AppStage>((ref) {
  final entrance = ref.watch(entranceProvider);
  final session = ref.watch(sessionControllerProvider);
  if (!entrance.drawn || session is SessionRestoring) return const LaunchStage();
  if (session is SignedIn || entrance.browsing) return const ShopStage();
  return switch (session) {
    SessionUnreachable(:final failure) => UnreachableStage(failure),
    _ => const WelcomeStage(),
  };
});
