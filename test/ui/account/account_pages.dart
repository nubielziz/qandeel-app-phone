import 'package:flutter/widgets.dart';
import 'package:imei_hub/core/session/account_family.dart';

import '../../support/contract.dart';
import '../support/live.dart';

/// The QR code of the contract's example address, as the API draws it: the example itself holds an empty picture.
const qrSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 49 49" shape-rendering="crispEdges">'
    '<path fill="#ffffff" d="M0 0h49v49H0z"/><path stroke="#000000" d="'
    'M4 4.5h7m1 0h2m5 0h1m1 0h1m2 0h1m3 0h3m1 0h3m3 0h7'
    'M4 5.5h1m5 0h1m3 0h2m1 0h4m2 0h4m1 0h1m3 0h1m1 0h1m1 0h1m1 0h1m5 0h1'
    'M4 6.5h1m1 0h3m1 0h1m1 0h2m1 0h2m2 0h1m1 0h1m1 0h2m1 0h1m2 0h1m1 0h4m1 0h1m1 0h1m1 0h3m1 0h1'
    'M4 7.5h1m1 0h3m1 0h1m4 0h2m1 0h3m2 0h1m2 0h3m5 0h1m3 0h1m1 0h3m1 0h1'
    'M4 8.5h1m1 0h3m1 0h1m3 0h1m1 0h1m2 0h2m2 0h2m1 0h1m2 0h1m4 0h1m3 0h1m1 0h3m1 0h1'
    'M4 9.5h1m5 0h1m1 0h1m1 0h5m1 0h1m3 0h1m1 0h1m1 0h1m3 0h3m3 0h1m5 0h1'
    'M4 10.5h7m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h7'
    'M13 11.5h2m1 0h3m1 0h1m1 0h1m3 0h2m3 0h2m1 0h1'
    'M4 12.5h1m1 0h1m3 0h2m3 0h1m1 0h2m1 0h1m2 0h1m1 0h1m1 0h2m1 0h1m3 0h3m2 0h1m2 0h1m1 0h1'
    'M4 13.5h1m3 0h1m2 0h1m1 0h2m2 0h3m9 0h1m1 0h3m1 0h1m1 0h7'
    'M6 14.5h1m3 0h2m1 0h1m2 0h1m1 0h1m1 0h1m1 0h3m1 0h1m2 0h1m1 0h3m1 0h6m2 0h2'
    'M4 15.5h6m5 0h1m1 0h1m1 0h1m2 0h1m1 0h1m3 0h1m1 0h1m1 0h1m2 0h1m4 0h2m1 0h1'
    'M5 16.5h1m1 0h4m2 0h1m5 0h1m3 0h2m5 0h3m4 0h2m4 0h1'
    'M4 17.5h1m2 0h1m3 0h2m3 0h1m4 0h1m2 0h1m4 0h2m1 0h1m3 0h1m1 0h2m1 0h1m1 0h2'
    'M4 18.5h1m1 0h5m8 0h4m1 0h1m1 0h2m1 0h2m1 0h1m1 0h2m2 0h1m1 0h1m1 0h1'
    'M6 19.5h2m4 0h1m3 0h1m4 0h4m6 0h3m2 0h2m1 0h1m3 0h2'
    'M4 20.5h3m1 0h1m1 0h1m1 0h1m3 0h1m1 0h3m1 0h1m2 0h4m5 0h1m3 0h1m5 0h1'
    'M6 21.5h1m4 0h2m2 0h1m1 0h1m3 0h3m3 0h1m1 0h3m3 0h1m1 0h3m1 0h1m2 0h1'
    'M5 22.5h1m3 0h2m1 0h4m2 0h2m4 0h5m2 0h1m1 0h3m1 0h1m2 0h1m1 0h3'
    'M5 23.5h2m2 0h1m1 0h2m4 0h3m1 0h1m2 0h1m1 0h1m2 0h1m2 0h1m2 0h2m6 0h1'
    'M4 24.5h1m2 0h1m2 0h1m1 0h2m2 0h1m1 0h1m1 0h2m1 0h4m1 0h2m1 0h4m3 0h2m3 0h1'
    'M4 25.5h1m2 0h3m1 0h2m1 0h1m1 0h1m2 0h2m2 0h1m1 0h4m2 0h3m1 0h2m1 0h1m1 0h3m1 0h1'
    'M5 26.5h2m3 0h7m2 0h5m1 0h1m1 0h1m1 0h3m3 0h1m1 0h2m1 0h2m2 0h1'
    'M5 27.5h1m1 0h2m2 0h1m5 0h1m2 0h1m1 0h1m1 0h3m1 0h1m2 0h1m2 0h1m1 0h1m1 0h1m3 0h1m1 0h1'
    'M6 28.5h1m1 0h1m1 0h2m3 0h1m2 0h1m6 0h3m1 0h1m1 0h1m5 0h2m3 0h1'
    'M5 29.5h2m1 0h1m3 0h1m4 0h3m3 0h1m3 0h6m1 0h2m2 0h2m1 0h1m1 0h2'
    'M4 30.5h4m1 0h4m1 0h2m1 0h1m4 0h1m2 0h1m1 0h1m3 0h1m1 0h1m1 0h3m1 0h5'
    'M5 31.5h1m1 0h1m1 0h1m1 0h1m2 0h1m1 0h1m3 0h2m4 0h1m3 0h3m1 0h1m5 0h2m2 0h1'
    'M5 32.5h1m1 0h1m2 0h1m2 0h1m1 0h1m1 0h3m2 0h2m3 0h2m5 0h1m1 0h2m1 0h1m3 0h2'
    'M8 33.5h2m2 0h1m5 0h4m4 0h1m1 0h3m8 0h1m1 0h1m1 0h1'
    'M4 34.5h4m2 0h1m2 0h2m3 0h1m1 0h1m1 0h2m1 0h1m2 0h4m1 0h2m1 0h1m1 0h6'
    'M6 35.5h1m1 0h2m3 0h1m1 0h4m2 0h1m5 0h3m3 0h4m6 0h1'
    'M4 36.5h4m1 0h5m1 0h3m1 0h1m2 0h2m1 0h2m1 0h1m2 0h1m1 0h2m1 0h5m2 0h2'
    'M12 37.5h2m6 0h1m1 0h2m1 0h3m2 0h5m1 0h1m3 0h1m3 0h1'
    'M4 38.5h7m1 0h6m1 0h1m1 0h3m3 0h4m5 0h1m1 0h1m1 0h1m1 0h1m1 0h1'
    'M4 39.5h1m5 0h1m4 0h1m2 0h1m3 0h2m1 0h1m1 0h1m2 0h4m2 0h1m3 0h1'
    'M4 40.5h1m1 0h3m1 0h1m2 0h1m1 0h1m1 0h2m1 0h4m1 0h1m1 0h7m1 0h7'
    'M4 41.5h1m1 0h3m1 0h1m2 0h5m2 0h4m1 0h1m1 0h2m1 0h3m4 0h1m2 0h1'
    'M4 42.5h1m1 0h3m1 0h1m1 0h1m4 0h3m2 0h4m1 0h1m3 0h3m1 0h1m1 0h1m2 0h5'
    'M4 43.5h1m5 0h1m3 0h2m1 0h2m2 0h2m1 0h4m1 0h4m3 0h1M4 44.5h7m1 0h2m6 0h5m1 0h3m1 0h1m1 0h1m3 0h1m1 0h4m2 0h1'
    '"/></svg>\n';

/// The account as the API gives it from now on.
void accountIs(LiveScreen screen, Map<String, Object?> changes, {AccountFamily family = AccountFamily.store}) {
  final route = family == AccountFamily.client ? '/client/auth/me' : '/store/v1/me';
  screen.api.reply('GET', route, {...contractRoute('GET', route).example! as Map<String, dynamic>, ...changes});
}

/// A page under the one a test opens, for what leads back.
class PageBefore extends StatelessWidget {
  const PageBefore(this.next, {super.key});

  final Widget next;

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      onTap: () => Navigator.push(
        context,
        PageRouteBuilder<void>(pageBuilder: (_, _, _) => next, transitionDuration: Duration.zero),
      ),
      child: const Text('Security'),
    ),
  );
}
