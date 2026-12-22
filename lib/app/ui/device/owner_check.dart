import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// How a request for the fingerprint ended.
enum OwnerAnswer {
  confirmed,

  /// The person closed it, or the phone took it away. Nothing has to be said.
  dismissed,

  /// The phone has neither a fingerprint nor a screen lock any more.
  unavailable,

  /// Too many wrong tries: the phone refuses for a while.
  locked,
}

/// Asks the person in front of the phone for the fingerprint, the face or the screen lock.
abstract interface class OwnerCheck {
  /// Whether the phone has a screen lock at all.
  Future<bool> isAvailable();

  Future<OwnerAnswer> ask(String reason);
}

final class DeviceOwnerCheck implements OwnerCheck {
  DeviceOwnerCheck();

  final _device = LocalAuthentication();

  @override
  Future<bool> isAvailable() async {
    try {
      return await _device.isDeviceSupported();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<OwnerAnswer> ask(String reason) async {
    try {
      // The camera or a call can cover the question: it is asked again when the app is back.
      final confirmed = await _device.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
      return confirmed ? OwnerAnswer.confirmed : OwnerAnswer.dismissed;
    } on LocalAuthException catch (failure) {
      return switch (failure.code) {
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware => OwnerAnswer.unavailable,
        LocalAuthExceptionCode.temporaryLockout || LocalAuthExceptionCode.biometricLockout => OwnerAnswer.locked,
        _ => OwnerAnswer.dismissed,
      };
    }
  }
}

final ownerCheckProvider = Provider<OwnerCheck>((ref) => DeviceOwnerCheck());
