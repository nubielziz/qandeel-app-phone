import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/checkout/domain/balance_option.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/checkout_access.dart';
import 'package:imei_hub/features/checkout/domain/countdown.dart';
import 'package:imei_hub/features/checkout/domain/payment_wait.dart';
import 'package:imei_hub/features/checkout/domain/placed_errors.dart';
import 'package:imei_hub/features/session/data/account_profile_dto.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import '../../../support/contract.dart';

SignedIn _account(String kind, {String country = 'DE'}) {
  final json = contractRoute('GET', '/store/v1/me').example! as Map<String, dynamic>;
  return SignedIn(
    AccountProfileDto.fromJson({
      ...json,
      'email': 'buyer@example.com',
      'country': country,
      'rank': {...json['rank'] as Json, 'kind': kind},
    }).toDomain(),
  );
}

Money _usd(String amount) => Money.parse(amount, 'USD');

Wallet _wallet({String available = '20.0000', bool enabled = true, DateTime? frozenAt}) => Wallet.retail(
  balance: _usd(available),
  reserved: _usd('0'),
  creditLimit: _usd('0'),
  available: _usd(available),
  isEnabled: enabled,
  hasCardTopUps: false,
  frozenAt: frozenAt,
  pendingTopUps: PendingTopUps(count: 0, amount: _usd('0')),
  limits: TopUpLimits(
    minTopUp: _usd('0'),
    maxTopUp: _usd('0'),
    maxBalance: _usd('0'),
    room: _usd('0'),
    topUpsLeftToday: 0,
    amountLeftToday: _usd('0'),
  ),
);

BalanceOption _option({bool payable = true, String total = '20.0000', bool signedIn = true, Wallet? wallet}) =>
    balanceOption(balancePayable: payable, total: _usd(total), signedIn: signedIn, wallet: wallet);

void main() {
  group('who may open a checkout', () {
    CheckoutAccess access(SessionState state, {bool guests = false}) => checkoutAccess(state, guestCheckout: guests);

    test('a merchant orders through its own order form, also while guests are let in', () {
      expect(access(_account('merchant')), isA<AccessMerchant>());
      expect(access(_account('merchant'), guests: true), isA<AccessMerchant>());
    });

    test('a retail account buys with its own email and country', () {
      final form = access(_account('retail')) as AccessAccount;
      expect((form.email, form.country), ('buyer@example.com', 'DE'));
      expect((access(_account('retail', country: '')) as AccessAccount).country, isNull);
    });

    test('only the exact word merchant leaves the retail form', () {
      for (final kind in ['', 'partner', 'MERCHANT', 'merchant ']) {
        expect(access(_account(kind)), isA<AccessAccount>(), reason: kind);
      }
    });

    test('a visitor signs in first, unless guests may buy', () {
      expect(access(const SignedOut()), isA<AccessNeedsSignIn>());
      expect(access(const SignInPending(SignInStep.code)), isA<AccessNeedsSignIn>());
      expect(access(const SignedOut(), guests: true), isA<AccessGuest>());
    });

    test('a session that is not read is not "signed out"', () {
      expect(access(const SessionRestoring(), guests: true), isA<AccessUndecided>());
      const failure = NetworkFailure();
      expect((access(const SessionUnreachable(failure)) as AccessUndecided).failure, failure);
    });
  });

  group('paying from the balance', () {
    test('the balance that equals the total can pay it', () {
      expect(_option(wallet: _wallet()), isA<BalanceReady>());
      expect(_option(total: '20.0001', wallet: _wallet()), isA<BalanceInsufficient>());
      expect(
        _option(
          total: '0.3000',
          wallet: _wallet(available: '0.3000'),
        ),
        isA<BalanceReady>(),
      );
      expect(
        _option(
          total: '0.3001',
          wallet: _wallet(available: '0.3000'),
        ),
        isA<BalanceInsufficient>(),
      );
      expect(_option(wallet: _wallet(available: '0.0000')), isA<BalanceInsufficient>());
      expect(_option(wallet: _wallet(available: '-5.0000')), isA<BalanceInsufficient>());
    });

    test('a balance on hold pays nothing, however much it holds', () {
      expect(_option(wallet: _wallet(frozenAt: DateTime.utc(2026))), isA<BalanceFrozen>());
    });

    test('a switched off or unread wallet is not offered, nor a merchant wallet', () {
      expect(_option(wallet: _wallet(enabled: false)), isA<BalanceHidden>());
      expect(_option(), isA<BalanceHidden>());
      final merchant = Wallet.merchant(
        balance: _usd('99'),
        reserved: _usd('0'),
        creditLimit: _usd('0'),
        available: _usd('99'),
      );
      expect(_option(wallet: merchant), isA<BalanceHidden>());
      expect(_option(payable: false, wallet: merchant), isA<BalanceHidden>());
    });

    test('an ended session asks to sign in, whatever wallet was read before', () {
      expect(_option(signedIn: false), isA<BalanceSignIn>());
      expect(_option(signedIn: false, wallet: _wallet()), isA<BalanceSignIn>());
    });

    test('a checkout opened without the account offers only a new one', () {
      expect(_option(payable: false, wallet: _wallet()), isA<BalanceReopen>());
      expect(_option(payable: false, total: '999', wallet: _wallet()), isA<BalanceReopen>());
      expect(_option(payable: false, signedIn: false, wallet: _wallet()), isA<BalanceHidden>());
      expect(_option(payable: false, wallet: _wallet(enabled: false)), isA<BalanceHidden>());
    });

    test('says that USD is taken only when another currency is shown', () {
      final ready = _option(total: '4.7900', wallet: _wallet());
      expect(ready.note('GBP'), r'This order takes $4.79 from your balance.');
      expect(ready.note('USD'), isNull);
      expect(
        _option(total: '25', wallet: _wallet()).note('USD'),
        r'Your balance is lower than this order: $20.00 available, $25.00 needed.',
      );
    });

    test('waits what the API asks for, from 1 to 10 seconds', () {
      expect(balanceWait(null), const Duration(seconds: 1));
      expect(balanceWait(Duration.zero), const Duration(seconds: 1));
      expect(balanceWait(const Duration(milliseconds: 2500)), const Duration(seconds: 3));
      expect(balanceWait(const Duration(minutes: 1)), const Duration(seconds: 10));
    });
  });

  group('field errors', () {
    FieldFailure error(String field, [String code = 'custom']) => FieldFailure(field: field, code: code);
    final drawn = drawnPaths(fieldKeys: ['imei', 'model'], email: true, country: true, region: false, quantity: false);

    test('go under their box, the first of each', () {
      final placed = placeFieldErrors([
        error('inputs.imei', 'INVALID_IMEI'),
        error('email', 'required'),
        error('email', 'custom'),
      ], drawn);
      expect(placed.fields.keys, ['inputs.imei', 'email']);
      expect(placed.fields['email']!.code, 'required');
      expect(placed.unplaced, isNull);
    });

    test('without a box become the message of the form and are never lost', () {
      for (final path in ['imei', 'inputs.other', 'body', 'query', 'utm', 'quantity', 'region', 'currency']) {
        final placed = placeFieldErrors([error(path, 'first'), error('body', 'second')], drawn);
        expect(placed.fields, isEmpty, reason: path);
        expect(placed.unplaced!.code, 'first', reason: path);
      }
    });

    test('about the service are set apart from the rest', () {
      final placed = placeFieldErrors([error('body'), error('serviceId', 'not_orderable')], drawn);
      expect((placed.service!.code, placed.unplaced!.field), ('not_orderable', 'body'));
    });

    test('the drawn boxes are only those asked for', () {
      expect(drawnPaths(fieldKeys: const [], email: true, country: true, region: true, quantity: true), {
        'email',
        'country',
        'region',
        'quantity',
      });
      expect(drawnPaths(fieldKeys: ['imei'], email: false, country: false, region: false, quantity: false), {
        'inputs.imei',
      });
    });
  });

  group('the countdown', () {
    test('counts whole seconds, rounded up and never below zero', () {
      final now = DateTime.utc(2026, 11, 7, 12);
      expect(secondsLeft(now.add(const Duration(milliseconds: 2500)), now), 3);
      expect(secondsLeft(now, now), 0);
      expect(secondsLeft(now.subtract(const Duration(minutes: 1)), now), 0);
    });

    test('shows minutes and seconds', () {
      expect([clockText(0), clockText(75), clockText(1800)], ['00:00', '01:15', '30:00']);
    });
  });

  test('a 429 waits what the API asks for, never less than 3 seconds', () {
    expect(waitAfterRateLimit(null), const Duration(seconds: 5));
    expect(waitAfterRateLimit(const Duration(seconds: 1)), const Duration(seconds: 3));
    expect(waitAfterRateLimit(const Duration(seconds: 40)), const Duration(seconds: 40));
  });

  test('missing consents never include marketing already given or a word the app does not know', () {
    const consent = CheckoutConsent(
      requiredPurposes: [ConsentPurpose.terms, ConsentPurpose.privacy, ConsentPurpose.unknown],
      granted: [ConsentPurpose.terms],
      complete: false,
    );
    expect(consent.missing, [ConsentPurpose.privacy]);
  });
}
