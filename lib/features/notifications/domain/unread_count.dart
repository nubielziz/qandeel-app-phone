import 'package:imei_hub/core/format/numbers.dart';

/// The API counts unread items up to this number: a count of 100 means "that many or more".
const _cap = 100;

/// An unread count as the app keeps it: 0 to 100.
int clampUnread(num count) => count.clamp(0, _cap).toInt();

/// The text of the badge: "7", or "99+" at the cap.
String unreadBadge(int count) => count >= _cap ? '${_cap - 1}+' : formatNumber(count);
