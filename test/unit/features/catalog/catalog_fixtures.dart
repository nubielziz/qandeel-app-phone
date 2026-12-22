import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

/// The contract's example card, changed where a test needs it.
Map<String, dynamic> cardJson(
  int id, {
  String? title,
  int category = 1,
  String brand = 'Apple',
  String network = '',
  String gross = '10.0000',
}) {
  final example = (contractRoute('GET', '/store/v1/services').example! as List).first as Map<String, dynamic>;
  return {
    ...example,
    'id': id,
    'slug': 'service-$id',
    'title': title ?? 'Service $id',
    'brand': brand,
    'network': network,
    'category': {'id': category, 'slug': '$category-group', 'name': 'Group $category'},
    'price': {...example['price'] as Map<String, dynamic>, 'currency': 'USD', 'net': gross, 'gross': gross},
  };
}

/// An app whose shop offers the currencies of the contract's example: USD (the base) and GBP.
TestApp catalogApp({DateTime Function()? clock}) {
  final app = TestApp(clock: clock);
  app.api.example('GET', '/store/v1/config');
  return app;
}

/// Answers a list route with rows [from] to [to] of a list of [total].
FakeReply pageOfCards(int from, int to, {required int total, String? gross}) => FakeReply(
  200,
  [for (var id = from; id <= to; id++) cardJson(id, gross: gross ?? '10.0000')],
  {'x-total-count': '$total'},
);
