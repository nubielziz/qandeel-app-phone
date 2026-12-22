import '../support/live.dart';

const preferences = '/client/notification-preferences';

/// The settings of the design, in the order the API lists them.
Map<String, Object?> preferencesJson({String? threshold = '100.0000', Map<String, bool> email = const {}}) => {
  'email': {'address': 'ops@zainmobilehub.example'},
  'lowBalanceThreshold': threshold,
  'events': [
    for (final (event, label, on) in const [
      ('wallet.low_balance', 'Low wallet balance', true),
      ('service.price_changed', 'Price changes', true),
      ('deposit.approved', 'Deposit approved', true),
      ('invoice.paid', 'Invoice paid', true),
      ('order.completed', 'Order completed', true),
      ('order.failed', 'Order failed', true),
      ('broadcast.announcement', 'Announcements', false),
    ])
      {'event': event, 'label': label, 'email': email[event] ?? on},
  ],
};

/// The bodies of the saves so far.
List<Object?> savesOf(LiveScreen screen) => [for (final request in screen.api.sent('PUT', preferences)) request.body];
