import 'package:imei_hub/app/ui/common/logo_files.dart';

/// Other spellings of a logo's name as catalogs write them, as on the website.
const _aliases = {
  'att': 'at-t',
  'at-and-t': 'at-t',
  'tmobile': 't-mobile',
  'deutsche-telekom': 'telekom',
  'mobinil': 'orange',
  'iphone': 'apple',
  'ipad': 'apple',
  'mi': 'xiaomi',
  'redmi': 'xiaomi',
  'psn': 'playstation',
};

final _notInNames = RegExp('[^a-z0-9]+');

List<String> _wordsOf(String name) =>
    name.toLowerCase().split(_notInNames).where((word) => word.isNotEmpty).toList(growable: false);

/// The logo of a brand, or null when the shop has none. A longer name finds the logo of its first words: "Samsung FRP" the one
/// of Samsung.
String? brandLogo(String brand) => _logoAt(_wordsOf(brand), brandLogos, 'brands');

/// The logo of a carrier, by the same rule.
String? carrierLogo(String network) => _logoAt(_wordsOf(network), carrierLogos, 'carriers');

/// The first logo a title names anywhere: "USA AT&T - iPhone" the one of AT&T. For a row that has only the title of a service.
/// Away from the start a name of two or three letters is rather a word than a brand.
String? logoInTitle(String title) {
  final words = _wordsOf(title);
  for (var start = 0; start < words.length; start++) {
    final rest = words.sublist(start);
    final found = _logoAt(rest, brandLogos, 'brands') ?? _logoAt(rest, carrierLogos, 'carriers');
    if (found != null && (start == 0 || found.split('/').last.length >= 'at-t.webp'.length)) return found;
  }
  return null;
}

/// The logo of a ready-made way to pay, or null.
String? paymentLogo(String? preset) {
  // The automatic method is the same company.
  final name = preset == 'binance_pay_auto' ? 'binance_pay' : preset;
  return paymentLogos.contains(name) ? _file('payments', name!) : null;
}

String? _logoAt(List<String> words, Set<String> logos, String folder) {
  for (var length = words.length; length > 0; length--) {
    final name = words.take(length).join('-');
    for (final candidate in [name, ?_aliases[name]]) {
      if (logos.contains(candidate)) return _file(folder, candidate);
    }
  }
  return null;
}

String _file(String folder, String name) => 'assets/images/$folder/$name.webp';
