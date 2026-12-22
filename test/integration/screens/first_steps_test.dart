import 'package:flutter_test/flutter_test.dart';

import '../support/local_backend.dart';
import '../support/real_phone.dart';

void main() {
  usePhones();

  phoneTest('a merchant signs in and looks around', (phone) async {
    final account = await LocalBackend.instance.newAccount(isMerchant: true);
    await phone.look(2500);
    await phone.shoot('01-welcome');
    await phone.signIn(account);
    await phone.sees('Top Categories');
    await phone.look(1500);
    await phone.shoot('02-home');
    expect(phone.words, contains('Home'));
  });
}
