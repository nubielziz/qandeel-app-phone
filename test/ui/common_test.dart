import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/person_fields.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refusal.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/format/phone/country_search.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:material_ui/material_ui.dart';

import 'support/live.dart';
import 'support/pump.dart';

/// The connected parts on one page.
class _Form extends StatelessWidget {
  const _Form();

  @override
  Widget build(BuildContext context) => AppPage(
    child: Column(
      children: [
        TabHeader(
          'Form',
          end: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AccountBell(),
              AccountButton(ground: context.colors.stage, ink: AppColors.onStage),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppPage.side),
            child: Column(
              spacing: 14,
              children: [
                CountryField(country: 'JO', offered: dialCountries, onChanged: (_) {}),
                PhoneField(value: '+962 7 9000 0000', onChanged: (_) {}),
                PhoneField(value: '', error: 'Enter your phone number.', onChanged: (_) {}),
                const SecurityCheckCard(),
                const Refusal('The shop refused this.', reference: 'Reference: 7f3a'),
                OrderFieldBox(
                  field: const OrderField(key: 'imei', label: 'IMEI', type: OrderFieldType.imei, required: true),
                  value: '356938035643809',
                  onChanged: (_) {},
                ),
                OrderFieldBox(
                  field: const OrderField(key: 'sn', label: 'Serial', type: OrderFieldType.serial, required: false),
                  value: '',
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

void main() {
  setUpAll(loadAppFont);

  screenPictures(
    'common_form',
    prepare: (screen) async {
      screen.api.reply('GET', '/store/v1/me/notifications/unread-count', {'unread': 3});
      await screen.signIn(AccountFamily.store);
    },
    page: () => const _Form(),
    height: 1100,
  );
}
