import 'package:meta/meta.dart';

/// What the account's live stream tells the rest of the app. Notifications that arrived carry their list item in the
/// notifications feature; other features only need to know what to read again.
@immutable
sealed class LiveEvent {
  const LiveEvent();
}

/// Something happened to this account.
final class LiveNotice extends LiveEvent {
  const LiveNotice({required this.category, this.event, this.link});

  /// `order`, `payment`, `wallet`, `billing`, `support`, `account`, `price`, `announcement`, `marketing`, `alert`.
  final String category;

  /// The API's name of what happened (`order.completed`), or null.
  final String? event;

  /// The site path of the thing, or null.
  final String? link;
}

/// Events may have been missed (a reconnect, a return to the app): whatever is on screen is read again.
final class LiveResync extends LiveEvent {
  const LiveResync();
}
