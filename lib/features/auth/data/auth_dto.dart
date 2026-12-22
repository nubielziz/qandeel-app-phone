import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';
import 'package:json_annotation/json_annotation.dart';

part 'auth_dto.g.dart';

/// The next step: `POST /client/auth/sign-in` and `POST /client/auth/password/change`. The rest of the sign-in answer is
/// not read: the account says who signed in.
@JsonSerializable(createToJson: false)
final class SignInStepDto {
  const SignInStepDto({required this.next});

  factory SignInStepDto.fromJson(Json json) => _$SignInStepDtoFromJson(json);

  final String next;

  SignInNext toDomain() => wireValue(SignInNext.values, next, SignInNext.unknown);
}

/// `POST /store/v1/auth/verify`, without the account it also carries: the session reads that.
@JsonSerializable(createToJson: false)
final class LinkExchangeDto {
  const LinkExchangeDto({
    required this.next,
    required this.claimedOrders,
    required this.claimSkipped,
    required this.requestedHere,
    required this.maskedEmail,
    required this.passwordSet,
    required this.pendingDetails,
  });

  factory LinkExchangeDto.fromJson(Json json) => _$LinkExchangeDtoFromJson(json);

  final String next;
  final int claimedOrders;
  final String? claimSkipped;
  final bool requestedHere;
  final String maskedEmail;
  final bool? passwordSet;
  final PendingDetailsDto? pendingDetails;

  LinkExchange toDomain() {
    final step = wireValue(SignInNext.values, next, SignInNext.unknown);
    return LinkExchange(
      // A link never asks for a new password.
      next: step == SignInNext.password ? SignInNext.unknown : step,
      claimedOrders: claimedOrders,
      claimBusy: claimSkipped == 'busy',
      openedFor: requestedHere || maskedEmail.isEmpty ? null : maskedEmail,
      // A form that was applied leaves nothing to confirm.
      unfinished: passwordSet == true ? null : pendingDetails?.toDomain(),
    );
  }
}

/// The details of a sign-up form that were not applied. A password is never among them.
@JsonSerializable(createToJson: false)
final class PendingDetailsDto {
  const PendingDetailsDto({
    required this.firstName,
    required this.lastName,
    required this.country,
    required this.phone,
  });

  factory PendingDetailsDto.fromJson(Json json) => _$PendingDetailsDtoFromJson(json);

  final String firstName;
  final String lastName;
  final String country;
  final String phone;

  PersonDetails toDomain() => PersonDetails(firstName: firstName, lastName: lastName, country: country, phone: phone);
}
