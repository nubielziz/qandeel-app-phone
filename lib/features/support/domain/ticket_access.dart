import 'package:meta/meta.dart';

/// How one ticket is reached. It shows no value in `toString`: a token opens the whole conversation.
@immutable
sealed class TicketAccess {
  const TicketAccess();
}

/// By the token of its link: tickets of guests and of retail accounts.
final class TicketByToken extends TicketAccess {
  const TicketByToken(this.token);

  final String token;

  @override
  bool operator ==(Object other) => other is TicketByToken && other.token == token;

  @override
  int get hashCode => token.hashCode;
}

/// By its number in the portal: tickets of merchants.
final class TicketById extends TicketAccess {
  const TicketById(this.id);

  final int id;

  @override
  bool operator ==(Object other) => other is TicketById && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
