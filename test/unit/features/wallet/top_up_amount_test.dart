import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/top_up_amount.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

import 'samples.dart';

Money _usd(String amount) => Money.parse(amount, accountCurrency);

PaymentMethod _method({String min = '0', String max = '0', String percent = '0', String fixed = '0'}) =>
    PaymentMethodDto.fromJson(
      methodJson({'minAmount': min, 'maxAmount': max, 'feePercent': percent, 'feeFixed': fixed}),
    ).toDomain();

final _card = _method(percent: '2.5000', fixed: '0.3000');
final _cliq = _method(min: '5.0000', max: '500.0000');

TopUpLimits _limits({
  String minTopUp = '5',
  String maxTopUp = '500',
  String room = '1000',
  int left = 5,
  String amountLeft = '1000',
}) => TopUpLimits(
  minTopUp: _usd(minTopUp),
  maxTopUp: _usd(maxTopUp),
  maxBalance: _usd('1000'),
  room: _usd(room),
  topUpsLeftToday: left,
  amountLeftToday: _usd(amountLeft),
);

/// The code of the problem of [amount] (null: the typed text is no amount), or null when it can be sent.
String? _problem(String? amount, {PaymentMethod? method, TopUpLimits? limits, bool noMethod = false}) =>
    topUpAmountProblem(
      amount == null ? null : _usd(amount),
      method: noMethod ? null : method ?? _card,
      limits: limits ?? _limits(),
    )?.code;

void main() {
  test('the limits of a top-up are the stricter of the two, and zero is none on either side', () {
    ({Money? min, Money? max}) limits(PaymentMethod? method, {String min = '5', String max = '500'}) =>
        effectiveTopUpLimits(method, _limits(minTopUp: min, maxTopUp: max));

    expect(limits(_method(min: '10', max: '300')), (min: _usd('10'), max: _usd('300')));
    expect(limits(_method(min: '1', max: '900')), (min: _usd('5'), max: _usd('500')));
    expect(limits(_card), (min: _usd('5'), max: _usd('500')));
    expect(limits(_card, min: '0', max: '0'), (min: null, max: null));
    expect(limits(null, min: '0', max: '0'), (min: null, max: null));
  });

  group('an amount that is sure to be refused', () {
    test('a fair amount is not refused', () {
      for (final amount in ['25', '5', '500']) {
        expect(_problem(amount), isNull, reason: amount);
      }
    });

    test('no amount', () {
      expect(_problem(null), 'amount_shape');
      expect(_problem(null, limits: _limits(left: 0)), 'amount_shape');
    });

    test('below the smallest and above the largest, the stricter of method and wallet', () {
      expect(_problem('2'), 'min');
      expect(_problem('4.9999'), 'min');
      expect(_problem('500.0001'), 'max');
      expect(_problem('600'), 'max');
      expect(_problem('8', method: _method(min: '10')), 'min');
      expect(_problem('400', method: _method(max: '300')), 'max');
      expect(_problem('4'), 'min');
    });

    test('a fee that eats the amount', () {
      final limits = _limits(minTopUp: '0');
      expect(
        _problem(
          '5',
          method: _method(percent: '2.5', fixed: '5'),
          limits: limits,
        ),
        'fee',
      );
      expect(
        _problem(
          '5',
          method: _method(fixed: '4.9999'),
          limits: limits,
        ),
        isNull,
      );
    });

    test('the room is compared with what arrives, and no room means full', () {
      expect(
        _problem(
          '100',
          method: _cliq,
          limits: _limits(room: '75'),
        ),
        'max_balance',
      );
      expect(
        _problem(
          '75',
          method: _cliq,
          limits: _limits(room: '75'),
        ),
        isNull,
      );
      expect(_problem('100', limits: _limits(room: '97.2')), isNull);
      expect(_problem('100', limits: _limits(room: '97.1999')), 'max_balance');
      expect(_problem('25', limits: _limits(room: '0')), 'max_balance');
    });

    test('what is left of 24 hours is compared with what is paid', () {
      expect(_problem('100', limits: _limits(amountLeft: '99.9999')), 'daily_amount');
      expect(_problem('100', limits: _limits(amountLeft: '100')), isNull);
      expect(_problem('25', limits: _limits(amountLeft: '0')), 'daily_amount');
      expect(_problem('100', limits: _limits(amountLeft: '99')), 'daily_amount');
      expect(_problem('100', limits: _limits(amountLeft: '97.2')), 'daily_amount');
    });

    test('no top-up left today wins over the amount', () {
      expect(_problem('25', limits: _limits(left: 0)), 'daily_count');
      expect(_problem('2', limits: _limits(left: 0)), 'daily_count');
    });

    test('without a method only the limits of the wallet count', () {
      expect(_problem('2', noMethod: true), 'min');
      expect(_problem('25', noMethod: true), isNull);
    });
  });

  test('the fee and what arrives are estimated, and nothing arrives when the fee takes all', () {
    expect(topUpEstimate(_usd('100'), _card), (fee: _usd('2.8'), net: _usd('97.2')));
    expect(topUpEstimate(_usd('25'), _cliq), (fee: _usd('0'), net: _usd('25')));
    expect(topUpEstimate(_usd('0.2'), _card), isNull);
  });

  group('the sentence of a problem', () {
    String sentence(String code, {PaymentMethod? method, TopUpLimits? limits}) =>
        AmountProblem.of(code, method: method, limits: limits).sentence;

    test('names the limit', () {
      expect(sentence('min', method: _cliq, limits: _limits()), r'The smallest top-up is $5.00.');
      expect(sentence('max', method: _cliq, limits: _limits()), r'The largest top-up is $500.00.');
      expect(
        sentence('max_balance', limits: _limits(room: '75')),
        r'This would take your balance over the most it can hold. You can add up to $75.00 more.',
      );
      expect(
        sentence('daily_amount', limits: _limits(amountLeft: '40')),
        r'This would go over the limit for 24 hours. You can add up to $40.00 today.',
      );
    });

    test('leaves out a limit it does not know', () {
      expect(sentence('min'), 'The amount is below the smallest top-up allowed.');
      expect(sentence('max'), 'The amount is above the largest top-up allowed.');
      expect(sentence('max_balance'), 'This would take your balance over the most it can hold. Try a smaller amount.');
      expect(sentence('daily_amount'), startsWith('This would go over the amount you can add in 24 hours.'));
    });

    test('says that there is no room or nothing left', () {
      expect(sentence('max_balance', limits: _limits(room: '0')), startsWith('Your wallet is full.'));
      expect(sentence('daily_amount', limits: _limits(amountLeft: '0')), startsWith('This would go over the amount'));
    });

    test('has one for every other code', () {
      expect(sentence('fee'), 'The fee would use up the whole amount. Enter a larger amount.');
      expect(sentence('daily_count'), startsWith('You have reached the number of top-ups'));
      for (final code in ['amount_shape', 'format', 'range']) {
        expect(sentence(code), 'Enter an amount like 50 or 12.50, with at most 4 decimals.', reason: code);
      }
      expect(sentence('not_chargeable'), startsWith('This payment method cannot charge this exact amount.'));
      expect(sentence('something_new'), 'Check this field.');
    });
  });
}
