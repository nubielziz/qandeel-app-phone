import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/features/orders/data/buyer_order_dto.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';
import 'package:imei_hub/features/orders/domain/order_action_notes.dart';
import 'package:imei_hub/features/orders/domain/order_draft.dart';
import 'package:imei_hub/features/orders/domain/order_filters.dart';
import 'package:imei_hub/features/orders/domain/order_refusal.dart';
import 'package:imei_hub/features/orders/domain/order_result.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

import '../../../support/contract.dart';
import 'orders_fixtures.dart';

List<String> _codes(int count) => [for (var i = 0; i < count; i++) 'CODE-${1000 + i}'];

ApiFailure _refused(List<(String, String)> fields) => ApiFailure(
  status: 422,
  code: ApiCodes.validationFailed,
  fields: [for (final (field, code) in fields) FieldFailure(field: field, code: code, message: 'Refused.')],
);

void main() {
  group('the codes of a result', () {
    test('are two or more lines, each one code', () {
      expect(splitCodes('ABCDEF123456\nGHIJKL789012'), ['ABCDEF123456', 'GHIJKL789012']);
      expect(splitCodes('\n  ABCDEF123456  \n\n\tGHIJKL789012\n\n'), ['ABCDEF123456', 'GHIJKL789012']);
      for (final end in ['\r\n', '\r']) {
        expect(splitCodes('${_codes(4).join(end)}$end'), _codes(4));
      }
    });

    test('are not one code, nor a reply in words', () {
      for (final text in [
        null,
        '',
        'ABCDEF123456',
        '\n\nABCDEF123456\n\n',
        'Not on the GSMA blacklist',
        'Your device is unlocked.\nRestart the phone and insert a new SIM.',
        'UNLOCKED-0001\nplease restart the phone',
        'ABCDEF123456\nGHIJ KL789012',
        'ABCDEF123456\nGHIJKL\t789012',
      ]) {
        expect(splitCodes(text), isNull, reason: '$text');
      }
    });

    test('have 6 to 128 characters each, and at most 200 are listed', () {
      final longest = 'A' * 128;
      expect(splitCodes('ABCDE\nGHIJKL789012'), isNull);
      expect(splitCodes('ABCDEF\nGHIJKL'), hasLength(2));
      expect(splitCodes('$longest\nGHIJKL'), hasLength(2));
      expect(splitCodes('${longest}A\nGHIJKL'), isNull);
      expect(splitCodes(_codes(200).join('\n')), hasLength(200));
      expect(splitCodes(_codes(201).join('\n')), isNull);
    });
  });

  group('the notes under Cancel', () {
    String? cancel(Map<String, Object?> facts) => orderActionNotes(order(facts)).cancel;

    test('says until when an order can be cancelled, with the seconds', () {
      expect(
        cancel({'canCancel': true, 'cancelUntil': '2026-11-09T17:45:12.000Z'}),
        'You can cancel until 5:45:12 PM UTC. After that the order is sent for processing.',
      );
      expect(cancel({'canCancel': true, 'cancelUntil': null}), isNull);
    });

    test('gives each reason its sentence, and none for a closed or unknown one', () {
      String? blocked(String? reason) => cancel({'canCancel': false, 'cancelBlocked': reason});
      expect(blocked('not_allowed'), 'This service does not allow cancelling orders.');
      expect(blocked('already_sent'), startsWith('This order was already sent for processing'));
      expect(blocked('in_progress'), 'Our team is already working on this order.');
      expect(blocked('closed'), isNull);
      expect(blocked('something_new'), isNull);
      expect(blocked(null), isNull);
    });

    test('lets the button win over a reason', () {
      expect(cancel({'canCancel': true, 'cancelUntil': null, 'cancelBlocked': 'already_sent'}), isNull);
    });
  });

  group('the notes under Verify', () {
    String? verify(Map<String, Object?> facts) => orderActionNotes(order(facts)).verify;

    test('says until when verification can be asked, with the date and the time', () {
      expect(
        verify({'canVerify': true, 'verifyUntil': '2026-11-09T17:45:00.000Z'}),
        'You can ask for verification until Nov 9, 2026, 5:45 PM UTC.',
      );
      expect(verify({'canVerify': true, 'verifyUntil': null, 'verifyBlocked': 'window_passed'}), isNull);
    });

    test('explains an order that is not completed or too old, and nothing else', () {
      String? blocked(String reason) => verify({'canVerify': false, 'verifyBlocked': reason});
      expect(blocked('not_completed'), 'You can ask for verification once the order is completed.');
      expect(blocked('window_passed'), 'The time to ask for verification has passed.');
      expect(blocked('not_allowed'), isNull);
      expect(blocked('already_requested'), isNull);
    });

    test('is independent of the note of Cancel', () {
      final notes = orderActionNotes(
        order({
          'canCancel': false,
          'cancelBlocked': 'not_allowed',
          'canVerify': false,
          'verifyBlocked': 'not_completed',
        }),
      );
      expect(notes.cancel, isNotNull);
      expect(notes.verify, isNotNull);
    });
  });

  test('words of the API the app does not know never break an order', () {
    final row = order({'status': 'held', 'source': 'fax', 'cancelBlocked': 'new', 'verifyBlocked': 'new', 'imei': ''});
    expect(row.status, OrderStatus.unknown);
    expect(row.status.isOpen, isTrue);
    expect(row.source, OrderSource.unknown);
    expect(row.imei, isNull);
    expect(OrderStatus.completed.isOpen, isFalse);
    expect(OrderStatus.rejected.isOpen, isFalse);
  });

  test('a number in the address of an order page is a merchant order, anything else a token', () {
    expect(merchantOrderId('42'), 42);
    for (final segment in ['0', '042', '42a', '12345678901234567', 'Tq8Zr3LmV1xN7cHk2YwB5d', '']) {
      expect(merchantOrderId(segment), isNull, reason: segment);
    }
  });

  test('a retail order is named by its number, and names the currency the buyer saw when it was another', () {
    final row = (contractRoute('GET', '/store/v1/me/orders').example! as List<dynamic>).first as Map<String, dynamic>;
    final paidInPounds = RetailOrderDto.fromJson({...row, 'id': 31, 'currency': 'GBP'}).toDomain();
    expect(paidInPounds.number, 'SF-31');
    expect(paidInPounds.paidIn, 'GBP');
    expect(paidInPounds.totalPrice.currency, 'USD');
    expect(RetailOrderDto.fromJson({...row, 'currency': 'USD'}).toDomain().paidIn, isNull);
  });

  group('the queries of the merchant list', () {
    Map<String, List<String>> query(MerchantOrderFilter filter) => encodeQuery(filter.query(start: 0, limit: 25));
    const newest = {
      '_start': ['0'],
      '_end': ['25'],
      '_sort': ['createdAt'],
      '_order': ['desc'],
    };

    test('start with the newest first', () => expect(query(const MerchantOrderFilter()), newest));

    test('carry each filter, the days as whole UTC days', () {
      expect(
        query(
          const MerchantOrderFilter(
            statuses: {OrderStatus.completed, OrderStatus.rejected},
            type: ServiceType.rent,
            search: '  iphone ',
            from: '2026-11-01',
            to: '2026-11-09',
          ),
        ),
        {
          ...newest,
          'q': ['iphone'],
          'status': ['completed', 'rejected'],
          'type': ['rent'],
          'createdAt_gte': ['2026-11-01T00:00:00.000Z'],
          'createdAt_lte': ['2026-11-09T23:59:59.999Z'],
        },
      );
    });

    test('sort four ways', () {
      List<String> sort(OrderSort sort) {
        final sent = query(MerchantOrderFilter(sort: sort));
        return [...sent['_sort']!, ...sent['_order']!];
      }

      expect(sort(OrderSort.oldest), ['createdAt', 'asc']);
      expect(sort(OrderSort.totalDown), ['totalPrice', 'desc']);
      expect(sort(OrderSort.totalUp), ['totalPrice', 'asc']);
    });

    test('send only real days, known words and 200 characters of search', () {
      expect(
        query(
          const MerchantOrderFilter(
            statuses: {OrderStatus.unknown},
            type: ServiceType.unknown,
            from: '2026-02-30',
            to: '09/11/2026',
          ),
        ),
        newest,
      );
      expect(query(MerchantOrderFilter(search: 'a' * 250))['q'], ['a' * 200]);
    });

    test('ask for what was meant by a number as people write and copy it', () {
      for (final typed in ['1042', '#1042', ' # 1042 ', 'Order #1042', 'order#1042', '\u0661\u0660\u0664\u0662']) {
        expect(orderSearch(typed), '1042', reason: typed);
      }
      expect(orderSearch('35 693803-564380 9'), '356938035643809');
      expect(orderSearch(' iPhone 15 Pro '), 'iPhone 15 Pro');
      expect(orderSearch('C39-XY 12'), 'C39-XY 12', reason: 'only a number is written without its spaces');
      expect(orderSearch('Order'), 'Order');
      expect(orderSearch('  '), '');
    });

    test('give the file the same filters, days included, without paging', () {
      const filter = MerchantOrderFilter(statuses: {OrderStatus.pending}, search: 'iphone', from: '2026-11-01');
      expect(encodeQuery(filter.exportQuery), {
        '_sort': ['createdAt'],
        '_order': ['desc'],
        'q': ['iphone'],
        'status': ['pending'],
        'createdAt_gte': ['2026-11-01T00:00:00.000Z'],
      });
    });
  });

  group('the order form', () {
    test('has details to enter for a field, a quantity to choose or a file, and for nothing else', () {
      expect(OrderDraft.start(service(fields: [])).needsDetails, isFalse);
      expect(OrderDraft.start(service(fields: [], min: 5, max: 5)).needsDetails, isFalse);
      expect(OrderDraft.start(service(fields: [], min: 1, max: 9)).needsDetails, isTrue);
      expect(OrderDraft.start(service(fields: [], packs: [5, 10])).needsDetails, isTrue);
      expect(OrderDraft.start(service(fields: [], type: 'file')).needsDetails, isTrue);
      expect(OrderDraft.start(service()).needsDetails, isTrue);
    });

    test('names the order by the main field, else by the first one', () {
      final flagged = service(fields: [field('note'), field('serial', main: true)]);
      expect(OrderDraft.start(flagged).mainField?.key, 'serial');
      expect(OrderDraft.start(service(fields: [field('note'), field('serial')])).mainField?.key, 'note');
      expect(OrderDraft.start(service(fields: [])).mainField, isNull);
    });

    test('lists every value in full as it is sent, without the empty ones', () {
      final draft = OrderDraft.start(
        service(
          fields: [
            field('note'),
            imeiField,
            field('list', type: 'imei_bulk'),
            field('extra', required: false),
          ],
        ),
      ).copyWith(values: {'note': '  call first ', 'imei': '49-015420-323751-8', 'list': '$imei, $otherImei'});
      expect(draft.reviewValues, [
        (label: 'Label of note', value: 'call first'),
        (label: 'Label of imei', value: imei),
        (label: 'Label of list', value: '$imei\n$otherImei'),
      ]);
    });

    test('names the first box with a message: the quantity, the fields in their order, the file', () {
      final draft = OrderDraft.start(service(type: 'file', min: 1, max: 9, fields: [field('a'), field('b')]));
      expect(draft.firstBox({fileBox: 'x', inputBox('b'): 'x', quantityBox: 'x'}), quantityBox);
      expect(draft.firstBox({fileBox: 'x', inputBox('b'): 'x', inputBox('a'): 'x'}), inputBox('a'));
      expect(draft.firstBox({fileBox: 'x', inputBox('gone'): 'x'}), fileBox);
      expect(draft.firstBox({}), isNull);
    });

    test('orders without a quantity only when the service sells one per order', () {
      expect(OrderDraft.start(service(fields: [])).body, {'serviceId': 42});
      expect(OrderDraft.start(service(fields: [], min: 5, max: 5)).body, {'serviceId': 42, 'quantity': 5});
      expect(OrderDraft.start(service(fields: [], packs: [5, 10])).body, {'serviceId': 42, 'quantity': 5});
    });

    test('keeps a typed quantity that the new rule sells and replaces one it does not', () {
      final draft = OrderDraft.start(service(fields: [], min: 1, max: 50)).copyWith(quantityText: '7');
      expect(draft.reread(service(fields: [], min: 5, max: 10)).quantityText, '7');
      expect(draft.reread(service(fields: [], min: 10, max: 20)).quantityText, '10');
      final unfinished = draft.copyWith(quantityText: '99');
      expect(unfinished.reread(service(fields: [], min: 1, max: 50)).quantityText, '99');
    });
  });

  group('a refusal of an order', () {
    final draft = OrderDraft.start(service(fields: [imeiField, field('note')]));
    final withFile = OrderDraft.start(service(type: 'file', fields: []));

    test('puts a problem on each box the form draws, the first one of a box', () {
      final read = readRefusal(
        _refused([('inputs.imei', 'invalid_imei'), ('inputs.imei', 'required'), ('quantity', 'invalid_quantity')]),
        draft,
      );
      expect(read.boxes.keys, [inputBox('imei'), quantityBox]);
      expect(read.boxes[inputBox('imei')], startsWith('Enter a valid 15-digit IMEI'));
      expect(read.refusal, isA<BoxesRefused>());
    });

    test('puts the file on its box only when the service takes a file', () {
      expect(readRefusal(_refused([('fileId', 'required')]), withFile).boxes.keys, [fileBox]);
      final read = readRefusal(_refused([('fileId', 'required')]), draft);
      expect(read.boxes, isEmpty);
      expect(read.refusal, isA<OrderFailed>());
    });

    test('says what no box can show, also beside boxes that were refused', () {
      for (final other in ['serviceId', 'body', 'imei', 'inputs.gone']) {
        final read = readRefusal(_refused([(other, 'required'), ('inputs.note', 'required')]), draft);
        expect(read.boxes.keys, [inputBox('note')], reason: other);
        expect(read.refusal, isA<OrderFailed>(), reason: other);
      }
    });

    test('carries both prices of a moved price', () {
      final read = readRefusal(
        const ApiFailure(
          status: 409,
          code: ApiCodes.priceChanged,
          extensions: {'listedPrice': '3.2000', 'currentPrice': '3.5000'},
        ),
        draft,
      );
      expect(
        read.refusal,
        isA<PriceChanged>()
            .having((r) => r.listed, 'listed', Money.parse('3.2', 'USD'))
            .having((r) => r.current, 'current', Money.parse('3.5', 'USD')),
      );
    });

    test('leads to the duplicate when the API names it', () {
      int? linked(Object? id) {
        final failure = ApiFailure(status: 409, code: ApiCodes.duplicateOrder, extensions: {'orderId': id});
        return (readRefusal(failure, draft).refusal as DuplicateOrder).orderId;
      }

      expect(linked(5), 5);
      for (final id in [null, 0, -3, 'x']) {
        expect(linked(id), isNull, reason: '$id');
      }
    });

    test('keeps the other refusals by their codes', () {
      OrderRefusal read(String code) => readRefusal(ApiFailure(status: 409, code: code), draft).refusal;
      expect(read(ApiCodes.insufficientFunds), isA<InsufficientFunds>());
      expect(read(ApiCodes.serviceDisabled), isA<OrderFailed>());
      expect(read(ApiCodes.serviceDisabled).failure.code, ApiCodes.serviceDisabled);
      expect(
        read(ApiCodes.walletFrozen),
        isA<OrderFailed>().having((r) => r.message, 'message', startsWith('Your wallet')),
      );
      expect(read(ApiCodes.idempotencyKeyReused), isA<EarlierOrderPlaced>());
      expect(read(ApiCodes.idempotencyInProgress), isA<OrderFailed>());
    });

    test('says when the order may have been placed', () {
      OrderRefusal read(Failure failure) => readRefusal(failure, draft).refusal;
      expect(read(const NetworkFailure()), isA<OrderUnsure>());
      expect(read(const ApiFailure(status: 500, code: 'INTERNAL_ERROR')), isA<OrderUnsure>());
      expect(read(const ApiFailure(status: 503, code: ApiCodes.maintenance)), isA<OrderFailed>());
    });

    test('waits what the API asks, from 1 to 10 seconds', () {
      expect(inProgressWait(null), const Duration(seconds: 1));
      expect(inProgressWait(Duration.zero), const Duration(seconds: 1));
      expect(inProgressWait(const Duration(seconds: 4)), const Duration(seconds: 4));
      expect(inProgressWait(const Duration(seconds: 90)), const Duration(seconds: 10));
    });
  });
}
