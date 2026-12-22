import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/content/application/content_controllers.dart';
import 'package:imei_hub/features/files/application/files_controllers.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import 'support/local_backend.dart';
import 'support/real_app.dart';

void main() {
  group('against the local backend', skip: LocalBackend.skip, () {
    test('a visitor reads the shop', () async {
      final app = RealApp();
      expect((await app.waitFor(sessionControllerProvider, (state) => state is! SessionRestoring)), isA<SignedOut>());
      final config = await app.loaded(shopConfigProvider);
      expect(config.currencies, isNotEmpty);
      expect((await app.loaded(currencyProvider)).code, config.baseCurrency);
      expect(await app.loaded(offeredCountriesProvider), isNotEmpty);
      final pages = await app.loaded(sitePagesProvider);
      for (final page in pages) {
        expect(await app.loaded(sitePageProvider(page.slug)), isNotNull, reason: page.slug);
      }
      final help = await app.loaded(helpCenterProvider);
      expect(help, isNotNull);
    });

    for (final isMerchant in [false, true]) {
      test(
        '${isMerchant ? 'a merchant' : 'a customer'} signs in, changes the profile, sends a file and signs out',
        () async {
          final account = await LocalBackend.instance.newAccount(isMerchant: isMerchant);
          final app = RealApp();
          await app.signIn(account);
          final profile = app.container.read(accountProvider)!;
          expect((profile.id, profile.email, profile.scope.isMerchant), (account.id, account.email, isMerchant));

          final session = app.container.read(sessionControllerProvider.notifier);
          expect((await session.updateProfile(const ProfileChanges(name: 'Renamed Person'))).name, 'Renamed Person');

          final wallet = await app.loaded(walletProvider);
          expect(wallet, isMerchant ? isA<MerchantWallet>() : isA<RetailWallet>());
          expect(wallet.balance, Money.zero(accountCurrency));

          final slot = fileUploadProvider((name: 'receipt', use: FileUse.document));
          app.watch(slot);
          final bytes = Uint8List.fromList('%PDF-1.4\n%%EOF\n'.codeUnits);
          await app.container
              .read(slot.notifier)
              .upload(UploadFile(name: 'receipt.pdf', mimeType: 'application/pdf', bytes: bytes));
          final upload = app.container.read(slot);
          expect(upload, isA<UploadDone>());

          if (isMerchant) {
            final download = fileDownloadProvider((upload as UploadDone).file.id);
            app.watch(download);
            final file = await app.container.read(download.notifier).download();
            expect(app.container.read(download).failure, isNull);
            expect(file?.bytes, bytes);
          }

          await session.signOut();
          expect(app.session, isA<SignedOut>());
          await expectLater(session.opened(), throwsA(isA<ApiFailure>()));
        },
      );
    }
  });
}
