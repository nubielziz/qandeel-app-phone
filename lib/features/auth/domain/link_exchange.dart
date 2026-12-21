import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';

part 'link_exchange.freezed.dart';

/// What using a sign-in link did.
@Freezed(toStringOverride: false)
abstract class LinkExchange with _$LinkExchange {
  const factory LinkExchange({
    required SignInNext next,

    /// How many orders placed as a guest moved onto the account.
    required int claimedOrders,

    /// The claim gave up because the records were busy; a later sign-in link tries again.
    required bool claimBusy,

    /// The masked address of the account when this app did not ask for the link, so it can be named with a way to sign out.
    required String? openedFor,

    /// What a sign-up link opened away from its form did not apply, to confirm and finish with a password; else null.
    required PersonDetails? unfinished,
  }) = _LinkExchange;
}
