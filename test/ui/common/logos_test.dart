import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/logo_files.dart';
import 'package:imei_hub/app/ui/common/logos.dart';
import 'package:imei_hub/app/ui/common/media_image.dart';
import 'package:imei_hub/app/ui/common/pictures.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/plate.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'helpers.dart';

/// A picture that cannot be had.
final class _NoPicture extends ImageProvider<_NoPicture> {
  const _NoPicture();

  @override
  Future<_NoPicture> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_NoPicture key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(Future.error(const SocketException('no answer')));
}

/// The names of the pictures in a folder of `assets/images`.
Set<String> _filesIn(String folder) => {
  for (final file in Directory('assets/images/$folder').listSync())
    if (file.path.endsWith('.webp')) file.uri.pathSegments.last.replaceAll('.webp', ''),
};

void main() {
  setUpAll(loadAppFont);

  group('the lists of the logos are the files:', () {
    for (final (folder, names) in [('brands', brandLogos), ('carriers', carrierLogos), ('payments', paymentLogos)]) {
      test(folder, () {
        expect(names.difference(_filesIn(folder)), isEmpty, reason: 'without a file');
        expect(_filesIn(folder).difference(names), isEmpty, reason: 'not in the list');
      });
    }
  });

  test('every country has a flag', () {
    expect({for (final country in countries) country.code.toLowerCase()}.difference(_filesIn('flags')), isEmpty);
  });

  group('a logo', () {
    test('is found by the names of the catalog', () {
      for (final (name, file) in [
        ('Apple', 'apple'),
        ('SAMSUNG', 'samsung'),
        ('Samsung FRP', 'samsung'),
        ('Xiaomi ', 'xiaomi'),
        ('Redmi', 'xiaomi'),
        ('iPhone', 'apple'),
        ('AT&T', null),
        ('', null),
        ('Nobody', null),
      ]) {
        expect(brandLogo(name), file == null ? isNull : 'assets/images/brands/$file.webp', reason: name);
      }
      for (final (name, file) in [
        ('AT&T', 'at-t'),
        ('AT and T', 'at-t'),
        ('T-Mobile USA', 't-mobile'),
        ('TMobile', 't-mobile'),
        ('Nobody', null),
      ]) {
        expect(carrierLogo(name), file == null ? isNull : 'assets/images/carriers/$file.webp', reason: name);
      }
    });

    test('is found in a title, but not where a short name is a word', () {
      expect(logoInTitle('USA AT&T - iPhone 15'), 'assets/images/carriers/at-t.webp');
      expect(logoInTitle('Check for Samsung'), 'assets/images/brands/samsung.webp');
      expect(logoInTitle('Unlock any EA phone'), isNull);
      expect(logoInTitle('Any phone'), isNull);
    });

    test('of a way to pay is the one of its company', () {
      expect(paymentLogo('binance_pay'), 'assets/images/payments/binance_pay.webp');
      expect(paymentLogo('binance_pay_auto'), paymentLogo('binance_pay'));
      expect(paymentLogo('bank_transfer'), paymentLogos.contains('bank_transfer') ? isNotNull : isNull);
      expect(paymentLogo(null), isNull);
    });
  });

  group('the picture of a service', () {
    ServiceArt art({String? path, String brand = '', ServiceType type = ServiceType.imei, String? title}) =>
        ServiceArt(type: type, picturePath: path, brand: brand, title: title);
    Finder asset(String name) => find.byWidgetPredicate(
      (it) => it is Image && it.image is AssetImage && (it.image as AssetImage).assetName == 'assets/images/$name',
    );

    test('is its own, else a logo, else the one of its kind, and only a logo keeps a margin', () {
      expect(art(path: '/store/v1/media/a1.webp', brand: 'Apple').fills, isTrue);
      expect(art(brand: 'Apple').fills, isFalse);
      expect(art().fills, isTrue);
      expect(art(type: ServiceType.rent).fills, isFalse);
      // Anything but a media path is no picture.
      expect(art(path: 'https://example.com/a1.webp', brand: 'Apple').fills, isFalse);
      expect(art(brand: 'Apple'), art(brand: 'Apple'));
      expect(art(brand: 'Apple'), isNot(art(brand: 'Samsung')));
    });

    testScreen('shows the logo while its own picture is not there', (screen) async {
      await screen.tester.pumpWidget(
        ProviderScope(
          overrides: [mediaPicturesProvider.overrideWithValue((_) => const _NoPicture())],
          child: themed(
            partsPage([
              Center(
                child: SizedBox(
                  width: 200,
                  height: 108,
                  child: art(path: '/store/v1/media/none.webp', brand: 'Apple').picture(),
                ),
              ),
            ]),
          ),
        ),
      );
      await screen.pass();
      expect(asset('brands/apple.webp'), findsOneWidget);
      final logo = screen.tester.getSize(asset('brands/apple.webp'));
      expect(screen.tester.takeException(), isNull);
      expect(logo.width, lessThan(200 * 0.63), reason: 'it keeps a margin in the frame of a photo');
    });

    testScreen('is an icon for a kind without one, dark enough for a light plate', (screen) async {
      await screen.show(partsPage([Plate(size: 50, child: art(type: ServiceType.rent).picture())]));
      final icon = screen.tester.widget<AppIcon>(find.byType(AppIcon));
      expect(icon.icon, LucideIcons.timer);
      for (final colors in [AppColors.light, AppColors.dark]) {
        final (ink, plate) = (icon.color!.computeLuminance(), colors.plate.computeLuminance());
        expect((plate + 0.05) / (ink + 0.05), greaterThan(4.5));
      }
    });
  });

  group('a way to pay', () {
    ShopPaymentMethod method(String code, {String? preset, String? path}) =>
        ShopPaymentMethod(code: code, name: code, supports3ds: false, preset: preset, logoPath: path);

    test('of a checkout is known by its name', () {
      PaymentIconKind kindOf(String code) => kindOfShopMethod(method(code));
      expect(kindOf('USDT_TRC20'), PaymentIconKind.crypto);
      expect(kindOf('arab_bank'), PaymentIconKind.bank);
      expect(kindOf('stripe'), PaymentIconKind.card);
    });

    testWidgets('fills its plate with a logo that has its own ground, and not with an uploaded picture', (
      tester,
    ) async {
      Future<bool> fills({String? preset, String? path}) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [mediaPicturesProvider.overrideWithValue((_) => const _NoPicture())],
            child: themed(PaymentPicture.ofShop(method('a', preset: preset, path: path), size: 44)),
          ),
        );
        return tester.widget<Plate>(find.byType(Plate)).fills;
      }

      expect(await fills(preset: 'instapay'), isTrue);
      expect(await fills(preset: 'binance_pay'), isFalse);
      expect(await fills(preset: 'instapay', path: '/store/v1/media/own.webp'), isFalse);
    });

    testScreen('that was used is shown by what is known of it', (screen) async {
      final read = Completer<void>();
      final offered = contractRoute('GET', '/client/payment-methods').example! as List;
      screen.api.on('GET', '/client/payment-methods', (_) async {
        await read.future;
        return FakeReply(200, offered);
      });
      await screen.signIn(AccountFamily.client);
      final id = (offered.single as Map)['id'] as int;
      await screen.show(
        partsPage([
          UsedMethodPicture(id, size: 44),
          const UsedMethodPicture(null, size: 44),
          const UsedMethodPicture(999, size: 44, code: 'binance_pay', type: MethodType.usdt),
          const UsedMethodPicture(998, size: 44, type: MethodType.bank),
          const UsedMethodPicture(997, size: 44),
        ]),
      );
      List<LucideIcon> icons() => [
        for (final icon in screen.tester.widgetList<AppIcon>(find.byType(AppIcon))) icon.icon,
      ];
      expect(find.byType(PaymentPicture), findsOneWidget, reason: 'a logo that is known waits for nothing');
      expect(icons(), [LucideIcons.fileText], reason: 'the others may still turn into a logo');
      read.complete();
      await screen.pass();
      expect(find.byType(PaymentPicture), findsNWidgets(3));
      expect(icons().skip(icons().length - 3), [LucideIcons.fileText, LucideIcons.landmark, LucideIcons.fileText]);
    });

    testScreen('has its uploaded picture, else the logo of its company, else an icon', (screen) async {
      await screen.show(
        partsPage([
          for (final it in [
            method('a', path: '/store/v1/media/own.webp'),
            method('b', preset: 'binance_pay'),
            method('visa'),
          ])
            PaymentPicture.ofShop(it, size: 44),
        ]),
      );
      expect(find.byType(Image), findsNWidgets(2));
      expect(screen.tester.widget<AppIcon>(find.byType(AppIcon)).icon, LucideIcons.creditCard);
    });
  });

  group('a flag', () {
    testScreen('is a globe where there is none', (screen) async {
      await screen.tester.runAsync(() async {
        await screen.tester.pumpWidget(themed(partsPage(const [Flag('JO'), Flag(null), Flag(''), Flag('zz')])));
        // The file of the third one is looked for on the disk.
        for (var i = 0; i < 100 && find.byType(AppIcon).evaluate().length < 3; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await screen.tester.pump();
        }
      });
      expect(find.byType(AppIcon), findsNWidgets(3));
      expect(screen.tester.takeException(), isNull);
    });
  });

  group('the account', () {
    test('has the first letters of its name', () {
      for (final (name, initials) in [
        ('Zain Mobile Hub', 'ZH'),
        ('  zain  ', 'Z'),
        ('', ''),
        ('محمد علي', 'مع'),
        ('😀 Shop', '😀S'),
      ]) {
        expect(initialsOf(name), initials, reason: name);
      }
    });

    testScreen('has its bell and its circle; a visitor has no bell', (screen) async {
      final semantics = screen.tester.ensureSemantics();
      Widget page() =>
          partsPage(const [AccountBell(), AccountButton(ground: Color(0xff111111), ink: Color(0xffffffff))]);
      await screen.show(page());
      expect(spoken(screen.tester), ['Account']);
      expect(find.byType(AppIcon), findsOneWidget, reason: 'a person for a visitor');
      await screen.tap(find.byType(AccountButton));
      expect(screen.routes.visited.single, isA<AccountDestination>());

      await screen.signIn(AccountFamily.client);
      await screen.show(page());
      final name = screen.container.read(accountProvider)!.name;
      expect(find.text(initialsOf(name)), findsOneWidget);
      expect(spoken(screen.tester), contains('Account'));
      expect(spoken(screen.tester).first, contains('3'));
      await screen.tap(find.byType(AccountBell));
      expect(screen.routes.visited.last, isA<NotificationsDestination>());
      semantics.dispose();
    }, overrides: [unreadCountProvider.overrideWithBuild((ref, _) => 3)]);
  });

  screenPictures(
    'parts_plates',
    prepare: (_) async {},
    page: () => partsPage([
      Row(
        spacing: 12,
        children: [
          for (final art in [
            ServiceArt(type: ServiceType.imei, brand: 'Apple'),
            ServiceArt(type: ServiceType.imei, network: 'AT&T'),
            ServiceArt(type: ServiceType.server, brand: 'Infinity Box'),
            ServiceArt(type: ServiceType.rent),
            ServiceArt(type: ServiceType.server),
          ])
            Plate(size: 50, line: true, fills: art.fills, child: art.picture(width: 50)),
        ],
      ),
      Row(
        spacing: 12,
        children: [
          for (final (preset, kind) in [
            ('binance_pay', PaymentIconKind.crypto),
            ('nowpayments', PaymentIconKind.crypto),
            (null, PaymentIconKind.bank),
            (null, PaymentIconKind.card),
          ])
            PaymentPicture(size: 44, preset: preset, kind: kind),
        ],
      ),
      const Row(spacing: 12, children: [Flag('JO'), Flag('US'), Flag('PS'), Flag(null)]),
    ]),
    height: 420,
  );
}
