import 'example_shop.dart';
import 'hand.dart';

/// The way of one merchant through the app: from the first start to an order with its result, the wallet, the other look of the
/// phone and the sign-out.
Future<void> walk(Hand hand, ExampleShop shop, {required void Function(String step) onStep}) async {
  Future<void> look(int seconds) => hand.look(Duration(seconds: seconds));

  await hand.sees('Premium IMEI checks and carrier unlocks', within: const Duration(seconds: 90));
  await look(2);
  await hand.shoot('01-welcome');
  onStep('the first start shows the welcome page');

  await hand.tap('Browse services');
  await hand.sees('How it works');
  await hand.shoot('02-visitor-home');
  await hand.tap('Search');
  await hand.type('Search services', 'iPhone 15 unlock');
  await hand.sees(ExampleShop.service);
  await hand.shoot('03-search');
  await hand.hideKeyboard();
  await hand.tap(ExampleShop.service);
  await hand.sees('Sign in to order this service.');
  await look(2);
  await hand.shoot('04-service');
  onStep('a visitor searches and opens a service');

  await hand.tap('Sign in');
  await hand.type('Email address', 'ali@example.com');
  await hand.type('Password', 'not-the-password', at: 1);
  await hand.hideKeyboard();
  await hand.shoot('05-sign-in');
  await hand.tap('Sign in');
  await hand.sees('The email or password is incorrect.');
  await hand.shoot('06-refused');
  onStep('a wrong password is refused');

  await hand.type('Password', ExampleShop.password, at: 1);
  await hand.hideKeyboard();
  await hand.tap('Sign in');
  await hand.sees('Order now');
  onStep('the right one signs in and leads back to the service');

  await hand.tap('Order now');
  await hand.type('IMEI', ExampleShop.imei);
  await hand.hideKeyboard();
  await hand.shoot('07-form');
  await hand.tap('Model');
  await hand.tap('iPhone 16');
  await hand.tap('Continue to payment');
  await hand.sees('Paid from your wallet');
  await look(1);
  await hand.shoot('08-review');
  await hand.tap(r'Pay $16.93');
  await hand.sees('Follow the order');
  await look(3);
  await hand.shoot('09-placed');
  onStep('an order is placed');

  shop.complete();
  await hand.tap('Follow the order');
  await hand.sees('iCloud status');
  await look(3);
  await hand.shoot('10-result');
  onStep('the order shows its result');

  await hand.restart();
  await hand.sees('Wallet', within: const Duration(seconds: 60));
  await look(3);
  await hand.shoot('11-home');
  onStep('the next start is still signed in');

  await hand.tap('Wallet');
  await hand.sees('Add funds');
  await look(2);
  await hand.shoot('12-wallet');
  await hand.tap('Add funds');
  await hand.sees('Bank transfer');
  await hand.tap('1');
  await hand.tap('0');
  await hand.tap('0');
  await hand.shoot('13-add-funds');
  await hand.tap('Continue');
  await hand.sees('INV-2026-0312');
  await look(3);
  await hand.shoot('14-transfer');
  onStep('a top-up shows how to pay it');

  await hand.back();
  await hand.back();
  await hand.tap('Home');
  await hand.tap('Account');
  await hand.sees('Security');
  await look(1);
  await hand.shoot('15-account');
  await hand.tap('Security');
  await look(2);
  await hand.shoot('16-security');
  await hand.back();
  await hand.tap('Sign out');
  await look(1);
  await hand.shoot('17-sign-out');
  await hand.tap('Sign out');
  await hand.sees('Sign in');
  await look(1);
  await hand.shoot('18-signed-out');
  await hand.restart();
  await hand.sees('Create an account', within: const Duration(seconds: 60));
  onStep('a sign-out holds after the next start');
}
