import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/steps.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/checkout/presentation/placed_page.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'merchant_answers.dart';

const _merchantOrder = PlacedOrder.merchant(placedId, service: serviceName, type: ServiceType.imei);

const _token = 'guest-order-token';
const _customerOrder = PlacedOrder.customer(_token, service: serviceName, type: ServiceType.imei);
const _trackedRoute = '/store/v1/orders/{token}';

Map<String, Object?> _tracked({
  String status = 'processing',
  String delivery = '6 min',
  List<String> timeline = const [],
}) => {
  ...contractRoute('GET', _trackedRoute).example! as Map<String, dynamic>,
  'status': status,
  'service': {'name': serviceName, 'type': 'imei', 'deliveryTime': delivery},
  'placedAt': '2026-11-09T10:41:00.000Z',
  'completedAt': null,
  'result': null,
  'timeline': [
    for (final (index, type) in ['created', 'paid', ...timeline].indexed)
      {'type': type, 'message': type, 'createdAt': '2026-11-09T10:${41 + index}:00.000Z'},
  ],
};

Future<void> _merchant(LiveScreen screen, Map<String, Object?> order) async {
  screen.api.reply('GET', orderRoute, order);
  await screen.signIn(AccountFamily.client);
}

Future<void> _customer(LiveScreen screen, Map<String, Object?> order) async {
  screen.api.reply('GET', _trackedRoute, order);
  await screen.signIn(AccountFamily.store);
}

OrderOrbit _ring(LiveScreen screen) => screen.tester.widget(find.byType(OrderOrbit));

/// An open order is read again every half a minute.
Future<void> _nextRead(LiveScreen screen) => screen.pass(30500);

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    // The page of the design: the API says the delivery time of a customer's order only.
    screenPictures(
      'buy_merchant_placed_customer',
      prepare: (screen) => _customer(screen, _tracked()),
      page: () => const PlacedPage(_customerOrder),
    );
    screenPictures(
      'buy_merchant_placed',
      prepare: (screen) => _merchant(screen, orderAnswer()),
      page: () => const PlacedPage(_merchantOrder),
    );
    screenPictures(
      'buy_merchant_placed_completed',
      prepare: (screen) => _merchant(
        screen,
        orderAnswer(
          status: 'completed',
          events: ['accepted', 'completed'],
          changes: {'completedAt': '2026-11-09T10:44:00.000Z'},
        ),
      ),
      page: () => const PlacedPage(_merchantOrder),
    );
    screenPictures(
      'buy_merchant_placed_rejected',
      prepare: (screen) =>
          _merchant(screen, orderAnswer(status: 'rejected', events: ['accepted', 'rejected', 'release'])),
      page: () => const PlacedPage(_merchantOrder),
    );
    screenPictures(
      'buy_merchant_placed_unread',
      prepare: (screen) async {
        screen.api.on('GET', orderRoute, (_) => FakeReply.unreachable());
        await screen.signIn(AccountFamily.client);
      },
      page: () => const PlacedPage(_merchantOrder),
    );
  });

  group('a placed order', () {
    testScreen('is followed while the page is open', (screen) async {
      await _merchant(screen, orderAnswer(status: 'pending'));
      await screen.show(const PlacedPage(_merchantOrder));
      expect(find.text('We received your order'), findsOneWidget);
      expect(find.text('Waiting to start'), findsOneWidget);
      expect(_ring(screen).stage, OrbitStage.paid);

      screen.api.reply('GET', orderRoute, orderAnswer(events: ['accepted']));
      await _nextRead(screen);
      expect(find.text('We are working on it'), findsOneWidget);
      expect(find.text('Waiting to start'), findsNothing);
      expect(_ring(screen).stage, OrbitStage.processing);

      screen.api.reply(
        'GET',
        orderRoute,
        orderAnswer(status: 'completed', changes: {'completedAt': '2026-11-09T10:44:00.000Z'}),
      );
      await _nextRead(screen);
      expect(find.text('Your order is complete'), findsOneWidget);
      expect(find.text('10:44 UTC'), findsOneWidget);
      expect(find.text('See the result'), findsOneWidget);
      expect(_ring(screen).stage, OrbitStage.completed);

      final reads = screen.api.sent('GET', orderRoute).length;
      await _nextRead(screen);
      expect(screen.api.sent('GET', orderRoute), hasLength(reads));
    });

    testScreen('is shown with what is known before the shop answers', (screen) async {
      final answer = Completer<FakeReply>();
      screen.api.on('GET', orderRoute, (_) => answer.future);
      await screen.signIn(AccountFamily.client);
      await screen.show(const PlacedPage(_merchantOrder));
      expect(find.text('Order #$placedId'), findsOneWidget);
      expect(find.text('Order placed'), findsOneWidget);
      expect(find.textContaining('UTC'), findsNothing);

      answer.complete(FakeReply(200, orderAnswer()));
      await screen.pass();
      expect(find.text('10:41 UTC'), findsOneWidget);
      expect(_ring(screen).stage, OrbitStage.processing);
    });

    testScreen('stays placed when its state cannot be read, and is asked for again', (screen) async {
      screen.api.on('GET', orderRoute, (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.client);
      await screen.show(const PlacedPage(_merchantOrder));
      expect(find.text('Order placed'), findsOneWidget);
      expect(find.textContaining('We could not load the newest state of your order.'), findsOneWidget);

      screen.api.reply('GET', orderRoute, orderAnswer());
      await screen.tap(find.text('Try again'));
      expect(find.textContaining('We could not load'), findsNothing);
      expect(find.text('We are working on it'), findsOneWidget);
    });

    testScreen('says where the money of a rejected order went', (screen) async {
      await _merchant(screen, orderAnswer(status: 'rejected', events: ['rejected', 'release']));
      await screen.show(const PlacedPage(_merchantOrder));
      expect(find.text('The amount was returned to your wallet.'), findsOneWidget);
      expect(find.text('Processing'), findsNothing);
      expect(_ring(screen).stage, OrbitStage.rejected);
    });

    testScreen('writes "Rejected" in the quiet ink, not in the gold of what goes well', (screen) async {
      await _merchant(screen, orderAnswer(status: 'rejected', events: ['rejected', 'release']));
      await screen.show(const PlacedPage(_merchantOrder));
      final words = screen.tester.widgetList<Text>(find.text('Rejected'));
      expect(words, hasLength(2));
      expect([for (final word in words) word.style?.color], isNot(contains(AppColors.gold)));
    });

    testScreen('keeps the work of an order that was rejected after it began', (screen) async {
      await _merchant(screen, orderAnswer(status: 'rejected', events: ['accepted', 'rejected', 'release']));
      await screen.show(const PlacedPage(_merchantOrder));
      expect(find.text('Processing'), findsOneWidget);
    });

    testScreen('does not promise a refund the shop did not make', (screen) async {
      await _customer(screen, _tracked(status: 'rejected', timeline: ['rejected']));
      await screen.show(const PlacedPage(_customerOrder));
      expect(find.text('Open the order to see why.'), findsOneWidget);
      expect(find.textContaining('returned'), findsNothing);
    });

    testScreen('uses the words of the shop for a delivery that is no plain time', (screen) async {
      await _customer(screen, _tracked(delivery: 'Instant'));
      await screen.show(const PlacedPage(_customerOrder));
      expect(find.text('We are working on it'), findsOneWidget);
      expect(find.textContaining('Delivery time: Instant'), findsOneWidget);
    });
  });

  group('the ways on', () {
    testScreen('lead to the order in the place of this page, and home', (screen) async {
      await _merchant(screen, orderAnswer());
      await screen.show(const PlacedPage(_merchantOrder));
      await screen.tap(find.text('Follow the order'));
      expect(screen.routes.replaced, [const AppDestination.order('$placedId')]);
      await screen.tap(find.text('Back to home'));
      expect(screen.routes.visited.last, const AppDestination.home());
    });

    testScreen('open a customer order by its token, which is never on the screen', (screen) async {
      await _customer(screen, _tracked());
      await screen.show(const PlacedPage(_customerOrder));
      expect(find.text('Your order'), findsOneWidget);
      expect(find.textContaining(_token), findsNothing);
      expect(find.bySemanticsLabel(RegExp(_token)), findsNothing);
      expect(find.bySemanticsLabel(RegExp('[Ss]hare')), findsNothing);
      await screen.tap(find.text('Follow the order'));
      expect(screen.routes.replaced, [const AppDestination.order(_token)]);
    });
  });

  group('the arrival', () {
    testScreen('is felt once, when the button has become the ring', (screen) async {
      final felt = <String>[];
      screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') felt.add('${call.arguments}');
        return null;
      });
      await _merchant(screen, orderAnswer());
      final paid = ValueNotifier(false);
      addTearDown(paid.dispose);
      await screen.show(
        ValueListenableBuilder(
          valueListenable: paid,
          builder: (_, paid, _) =>
              paid ? const PlacedPage(_merchantOrder, from: Rect.fromLTWH(16, 800, 380, 56)) : const SizedBox(),
        ),
      );
      paid.value = true;
      await screen.tester.pump();
      await screen.tester.pump(const Duration(milliseconds: 100));
      expect(felt, isEmpty);
      expect(_ring(screen).play, isFalse);
      await screen.pass(2000);
      expect(felt, ['HapticFeedbackType.successNotification']);
      expect(_ring(screen).play, isTrue);
      await _nextRead(screen);
      expect(felt, hasLength(1));
    });

    testScreen('needs no button to come from, and goes on from the paid stage of the page before', (screen) async {
      await _merchant(screen, orderAnswer());
      await screen.show(const PlacedPage(_merchantOrder));
      expect(_ring(screen).play, isTrue);
      expect(_ring(screen).from, OrbitStage.paid.travelled);
    });

    testScreen('starts the ring at nothing when the button hands over to it', (screen) async {
      await _merchant(screen, orderAnswer());
      await screen.show(const PlacedPage(_merchantOrder, from: Rect.fromLTWH(16, 800, 380, 56)));
      expect(_ring(screen).from, 0);
    });

    testScreen('fills the lines of the steps only once the list has arrived', (screen) async {
      await _merchant(screen, orderAnswer());
      final open = ValueNotifier(false);
      addTearDown(open.dispose);
      await screen.show(
        ValueListenableBuilder(
          valueListenable: open,
          builder: (_, open, _) => open ? const PlacedPage(_merchantOrder) : const SizedBox(),
        ),
      );
      bool filled() {
        final lines = screen.tester.renderObjectList<RenderBox>(
          find.descendant(of: find.byType(StepList), matching: find.byType(CustomPaint)),
        );
        final canvas = TestRecordingCanvas();
        lines.firstWhere((line) => line.size.width == 2).paint(TestRecordingPaintingContext(canvas), Offset.zero);
        return canvas.invocations.where((call) => call.invocation.memberName == #drawRect).length > 1;
      }

      open.value = true;
      await screen.tester.pump();
      for (var i = 0; i < 5; i++) {
        await screen.tester.pump(const Duration(milliseconds: 50));
      }
      expect(filled(), isFalse);
      await screen.pass(1500);
      expect(filled(), isTrue);
    });
  });
}
