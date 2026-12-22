import 'package:freezed_annotation/freezed_annotation.dart';

part 'telegram.freezed.dart';

/// How long a link to the bot works.
const telegramLinkLifetime = Duration(minutes: 10);

/// The least time between two reads that nobody asked for.
const _rereadGap = Duration(seconds: 3);

/// Whether a chat is connected, as the API says it.
@freezed
abstract class TelegramStatus with _$TelegramStatus {
  const factory TelegramStatus({
    /// False while the shop has no bot.
    required bool available,
    required bool linked,

    /// The Telegram name of the connected chat, without `@`, or null.
    required String? username,
    required DateTime? linkedAt,
  }) = _TelegramStatus;
}

/// A one-time link to the bot. It holds the code that connects a chat, so it is never printed.
@Freezed(toStringOverride: false)
abstract class TelegramLink with _$TelegramLink {
  const factory TelegramLink({required Uri url, required DateTime expiresAt}) = _TelegramLink;

  const TelegramLink._();

  bool hasExpired(DateTime now) => !expiresAt.isAfter(now);

  /// The same link with an end the app can trust: the API's while it lies ahead of [now] by no more than a link lives,
  /// else a whole lifetime from [now], so a wrong clock on the device cannot end a link at once or never.
  TelegramLink countedFrom(DateTime now) {
    final latest = now.add(telegramLinkLifetime);
    final trusted = expiresAt.isAfter(now) && !expiresAt.isAfter(latest);
    return trusted ? this : copyWith(expiresAt: latest);
  }
}

/// What the Telegram card shows.
@freezed
sealed class TelegramState with _$TelegramState {
  /// The shop has no bot, or the connection could not be read.
  const factory TelegramState.unavailable() = TelegramUnavailable;

  /// Nothing is connected. [expired] says that the last link ran out before it was used.
  const factory TelegramState.start({@Default(false) bool expired}) = TelegramStart;

  /// A link was made and the person has not pressed Start in Telegram yet.
  const factory TelegramState.waiting(TelegramLink link) = TelegramWaiting;

  const factory TelegramState.connected({required String? username, required DateTime? linkedAt}) = TelegramConnected;
}

/// The address of a link that may be opened: `https` on `t.me` itself, without a port, user info, space, control character
/// or backslash. Null for anything else.
Uri? telegramAddress(String url) {
  if (url.runes.any((c) => c <= 0x20 || (c >= 0x7f && c <= 0x9f) || c == 0x5c)) return null;
  final address = Uri.tryParse(url);
  final opens =
      address != null &&
      address.scheme == 'https' &&
      address.host == 't.me' &&
      address.port == 443 &&
      address.userInfo.isEmpty;
  return opens ? address : null;
}

/// Whether a read nobody asked for may start now. A clock that went back allows it, since the gap cannot be measured.
bool mayReread(DateTime? lastRead, DateTime now) =>
    lastRead == null || now.isBefore(lastRead) || now.difference(lastRead) >= _rereadGap;

/// The state after the API answered [status], coming from [before].
TelegramState telegramAfterRead(TelegramState? before, TelegramStatus status, DateTime now) {
  if (!status.available) return const TelegramState.unavailable();
  if (status.linked) return TelegramState.connected(username: status.username, linkedAt: status.linkedAt);
  return switch (before) {
    TelegramWaiting(:final link) when !link.hasExpired(now) => TelegramState.waiting(link),
    TelegramWaiting() || TelegramStart(expired: true) => const TelegramState.start(expired: true),
    _ => const TelegramState.start(),
  };
}
