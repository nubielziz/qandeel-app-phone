import 'dart:io';
import 'dart:math';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/app.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/device/phone_channel.dart';
import 'package:imei_hub/core/antibot/human_check.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/environment.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/support/live.dart' show FakePhone, FakeSecurityWidget;
import '../ui/support/pump.dart';
import 'example_shop.dart';
import 'hand.dart';

import 'way.dart';

/// The way of the emulator, without one: it fails as soon as a page of it has other words.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  HttpOverrides.global = null;
  setUpAll(loadAppFont);

  testWidgets('a merchant goes from the first start to a finished order', (tester) async {
    await tester.binding.setSurfaceSize(designPhone);
    usePhone(tester, size: designPhone);
    final semantics = tester.ensureSemantics();
    final shop = await ExampleShop.open();
    addTearDown(shop.close);
    final phone = _TestPhone(tester, shop);
    await phone.restart();
    final steps = <String>[];
    await walk(phone, shop, onStep: steps.add);
    expect(steps, isNotEmpty);
    await phone.end();
    semantics.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}

base class _TestPhone extends Hand {
  _TestPhone(this.tester, this.shop);

  final WidgetTester tester;
  final ExampleShop shop;
  final _secrets = MemorySecureStore();
  final _json = MemoryJsonStore();
  ProviderContainer? _container;
  int _starts = 0;

  @override
  Point<double> get size => Point(designPhone.width, designPhone.height);

  @override
  Future<List<Node>> nodes() async {
    final found = <Node>[];
    void visit(SemanticsNode node, Matrix4 place) {
      final here = place.multiplied(node.transform ?? Matrix4.identity());
      final data = node.getSemanticsData();
      if (!data.flagsCollection.isHidden) {
        final area = MatrixUtils.transformRect(here, node.rect);
        final words = [data.label, data.value, data.hint].where((text) => text.isNotEmpty).join('\n');
        if (words.isNotEmpty) {
          found.add((
            words: words,
            place: Rectangle(area.left, area.top, area.width, area.height),
            taps: data.hasAction(SemanticsAction.tap),
            writes: data.flagsCollection.isTextField,
            isNamed: true,
          ));
        }
      }
      node.visitChildren((child) {
        visit(child, here);
        return true;
      });
    }

    final ratio = tester.view.devicePixelRatio;
    for (final view in tester.binding.renderViews) {
      final root = view.owner?.semanticsOwner?.rootSemanticsNode;
      if (root != null) visit(root, Matrix4.diagonal3Values(1 / ratio, 1 / ratio, 1));
    }
    return found;
  }

  @override
  Future<void> touch(Point<double> place) => tester.tapAt(Offset(place.x, place.y));

  @override
  Future<void> drag(Point<double> from, Point<double> to) async {
    await tester.dragFrom(Offset(from.x, from.y), Offset(to.x - from.x, to.y - from.y));
    await look(const Duration(milliseconds: 300));
  }

  @override
  Future<void> write(String text) async => tester.testTextInput.enterText(text);

  @override
  Future<void> hideKeyboard() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await look(const Duration(milliseconds: 300));
  }

  @override
  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await look(const Duration(milliseconds: 600));
  }

  @override
  Future<void> look(Duration time) => tester.pump(time);

  @override
  Future<void> shoot(String name) async {}

  @override
  Future<void> restart() async {
    await end();
    final address = 'http://localhost:${shop.port}';
    final container = _container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        environmentProvider.overrideWithValue(
          AppEnvironment.fromValues({
            'APP_ENV': 'development',
            'API_BASE_URL': address,
            'SHOP_ORIGIN': 'http://localhost:5175',
            'TURNSTILE_SITE_KEY': 'test',
          }),
        ),
        secureStoreProvider.overrideWithValue(_secrets),
        jsonStoreProvider.overrideWithValue(_json),
        humanCheckProvider.overrideWithValue(const _AlwaysHuman()),
        phoneProvider.overrideWithValue(FakePhone()),
        securityWidgetProvider.overrideWithValue(FakeSecurityWidget()),
      ],
    );
    container.read(sessionControllerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(key: ValueKey(_starts++), container: container, child: const ImeiHubApp()),
    );
  }

  Future<void> end() async {
    final container = _container;
    if (container == null) return;
    await tester.pumpWidget(const SizedBox());
    container.dispose();
  }
}

final class _AlwaysHuman implements HumanCheck {
  const _AlwaysHuman();

  @override
  Future<String> token() async => 'token';
}
