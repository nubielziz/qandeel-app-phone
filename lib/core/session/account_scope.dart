import 'package:imei_hub/core/session/account_family.dart';
import 'package:meta/meta.dart';

/// Whose data a private controller holds. Every private controller watches it, so signing out or a new rank rebuilds them all
/// and nothing of the last account stays in memory.
@immutable
final class AccountScope {
  const AccountScope({required this.accountId, required this.family});

  final int accountId;
  final AccountFamily family;

  bool get isMerchant => family.isMerchant;

  @override
  bool operator ==(Object other) => other is AccountScope && other.accountId == accountId && other.family == family;

  @override
  int get hashCode => Object.hash(accountId, family);
}
