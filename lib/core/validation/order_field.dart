import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/core/validation/imei.dart';
import 'package:meta/meta.dart';

/// The types a custom field of a service can have.
enum OrderFieldType implements WireEnum {
  text('text'),
  number('number'),
  select('select'),
  textarea('textarea'),
  imei('imei'),
  imeiBulk('imei_bulk'),
  imeisv('imeisv'),
  serial('serial'),
  iccid('iccid'),
  eid('eid'),
  meid('meid'),
  ecid('ecid'),
  macAddress('mac_address'),
  miLockCode('mi_lock_code'),
  boxSn('box_sn'),
  unknown('');

  const OrderFieldType(this.wire);

  @override
  final String wire;
}

/// The keys a phone shows for a box.
enum FieldKeyboard { text, digits, decimal }

/// What a form needs to draw the box of a field.
final class FieldInput {
  const FieldInput({required this.maxLength, this.keyboard = FieldKeyboard.text, this.capitals = false, this.rows = 1});

  /// Room for the longest valid value with its separators.
  final int maxLength;
  final FieldKeyboard keyboard;

  /// The keyboard starts in capitals.
  final bool capitals;
  final int rows;

  bool get isArea => rows > 1;
}

/// The most IMEIs one list holds.
const maxImeis = 30;

/// How many IMEIs a typed list holds so far, valid or not.
int imeiCount(String typed) => _imeiLines(typed).length;

List<String> _imeiLines(String typed) =>
    typed.split(RegExp(r'[\r\n,;]')).map(normalizeImei).where((line) => line.isNotEmpty).toList();

/// The longest value the API stores.
const _maxStored = 500;
const _maxSummary = 40;

/// The form of the checked types whose value is one code.
final _codeForms = {
  OrderFieldType.imeisv: RegExp(r'^\d{16}$'),
  OrderFieldType.serial: RegExp(r'^[A-Z0-9]{5,30}$'),
  OrderFieldType.iccid: RegExp(r'^89\d{16,20}$'),
  OrderFieldType.eid: RegExp(r'^\d{32}$'),
  OrderFieldType.meid: RegExp(r'^([0-9A-F]{14,15}|\d{18})$'),
  OrderFieldType.ecid: RegExp(r'^((0x)?[0-9A-F]{8,16}|\d{8,20})$'),
  OrderFieldType.macAddress: RegExp(r'^[0-9A-F]{2}(:[0-9A-F]{2}){5}$'),
  OrderFieldType.miLockCode: RegExp(r'^[A-Za-z0-9-]{6,64}$'),
  OrderFieldType.boxSn: RegExp(r'^[A-Z0-9-]{4,32}$'),
};

/// The ways a MAC address may be written: alone, in pairs with ":" or "-", or in fours with ".".
final _macNotations = RegExp(
  r'^([0-9A-F]{12}|[0-9A-F]{2}(:[0-9A-F]{2}){5}|[0-9A-F]{2}(-[0-9A-F]{2}){5}|[0-9A-F]{4}(\.[0-9A-F]{4}){2})$',
  caseSensitive: false,
);

/// A custom field of a service, the same for retail, merchant and checkout. It judges a typed value the way the API will.
@immutable
final class OrderField {
  const OrderField({
    required this.key,
    required this.label,
    required this.type,
    required this.required,
    this.options = const [],
    this.isMainInput = false,
    String? pattern,
  }) : pattern = pattern == '' ? null : pattern;

  final String key;
  final String label;
  final OrderFieldType type;
  final bool required;

  /// The choices of a `select`.
  final List<String> options;
  final bool isMainInput;

  /// A regular expression the stored form must match.
  final String? pattern;

  /// The first problem of a typed value, in the order the API looks for them; null when there is none.
  FieldIssue? check(String typed) {
    // An IMEI box that holds only separators is empty; a checked code is empty only when it is white space.
    final empty = type == OrderFieldType.imei ? normalizeImei(typed).isEmpty : typed.trim().isEmpty;
    if (empty) return required ? const FieldIssue('required') : null;
    final value = _stored(typed);
    if (type == OrderFieldType.imeiBulk && _imeiLines(value).length > maxImeis) {
      return const FieldIssue('too_many_imeis');
    }
    if (value.length > _maxStored) return const FieldIssue('too_long');
    return _typeIssue(value) ?? _patternIssue(value);
  }

  /// What a request carries for a typed value; null when nothing is left, and the key is then left out.
  String? sent(String typed) {
    final value = switch (type) {
      OrderFieldType.imei || OrderFieldType.imeiBulk => _stored(typed),
      _ when _codeForms.containsKey(type) => latinDigits(typed).trim(),
      _ => typed.trim(),
    };
    return value.isEmpty ? null : value;
  }

  /// The text of a summary line: an IMEI masked, anything else on one line and cut short.
  String summary(String typed) {
    final value = sent(typed);
    if (value == null) return '';
    if (type == OrderFieldType.imei) return maskImei(value);
    final line = value.replaceAll(RegExp(r'\s+'), ' ');
    if (line.runes.length <= _maxSummary) return line;
    return '${String.fromCharCodes(line.runes.take(_maxSummary - 1))}…';
  }

  FieldInput get input => switch (type) {
    OrderFieldType.text || OrderFieldType.select || OrderFieldType.unknown => const FieldInput(maxLength: _maxStored),
    OrderFieldType.number => const FieldInput(maxLength: _maxStored, keyboard: FieldKeyboard.decimal),
    OrderFieldType.textarea => const FieldInput(maxLength: _maxStored, rows: 4),
    OrderFieldType.imei || OrderFieldType.imeisv => const FieldInput(maxLength: 24, keyboard: FieldKeyboard.digits),
    // A digits keyboard could not start a new line.
    OrderFieldType.imeiBulk => const FieldInput(maxLength: 1000, rows: 6),
    OrderFieldType.iccid => const FieldInput(maxLength: 32, keyboard: FieldKeyboard.digits),
    OrderFieldType.eid => const FieldInput(maxLength: 48, keyboard: FieldKeyboard.digits),
    OrderFieldType.serial => const FieldInput(maxLength: 40, capitals: true),
    OrderFieldType.meid || OrderFieldType.ecid => const FieldInput(maxLength: 32, capitals: true),
    OrderFieldType.macAddress => const FieldInput(maxLength: 24, capitals: true),
    OrderFieldType.miLockCode => const FieldInput(maxLength: 80),
    OrderFieldType.boxSn => const FieldInput(maxLength: 48, capitals: true),
  };

  /// The form the API judges, matches the pattern against and stores.
  String _stored(String typed) {
    switch (type) {
      case OrderFieldType.imei || OrderFieldType.imeisv || OrderFieldType.iccid || OrderFieldType.eid:
        return normalizeImei(typed);
      case OrderFieldType.meid:
        return normalizeImei(typed).toUpperCase();
      case OrderFieldType.imeiBulk:
        return _imeiLines(typed).join('\n');
      case OrderFieldType.serial || OrderFieldType.boxSn:
        return latinDigits(typed).replaceAll(RegExp(r'\s'), '').toUpperCase();
      case OrderFieldType.ecid:
        final compact = latinDigits(typed).replaceAll(RegExp(r'\s'), '').toUpperCase();
        return compact.startsWith('0X') ? '0x${compact.substring(2)}' : compact;
      case OrderFieldType.macAddress:
        final text = latinDigits(typed).trim();
        if (!_macNotations.hasMatch(text)) return text;
        final hex = text.replaceAll(RegExp('[:.-]'), '').toUpperCase();
        return [for (var i = 0; i < hex.length; i += 2) hex.substring(i, i + 2)].join(':');
      case OrderFieldType.miLockCode:
        return latinDigits(typed).trim();
      case OrderFieldType.text ||
          OrderFieldType.number ||
          OrderFieldType.select ||
          OrderFieldType.textarea ||
          OrderFieldType.unknown:
        return typed.trim();
    }
  }

  FieldIssue? _typeIssue(String value) {
    switch (type) {
      case OrderFieldType.number:
        return RegExp(r'^-?\d+(\.\d+)?$').hasMatch(value) ? null : const FieldIssue('not_a_number');
      case OrderFieldType.select:
        return options.isEmpty || options.contains(value) ? null : const FieldIssue('invalid_option');
      case OrderFieldType.imei:
        return checkImei(value);
      case OrderFieldType.imeiBulk:
        return _listIssue(value);
      default:
        final form = _codeForms[type];
        return form == null || form.hasMatch(value) ? null : FieldIssue('invalid_${type.wire}');
    }
  }

  /// The first bad or repeated line of a list; a list of separators only has no valid first line.
  FieldIssue? _listIssue(String value) {
    final lines = _imeiLines(value);
    if (lines.isEmpty) return const FieldIssue('invalid_imei', line: 1);
    final seen = <String>{};
    for (final (index, line) in lines.indexed) {
      if (!isValidImei(line)) return FieldIssue('invalid_imei', line: index + 1);
      if (!seen.add(line)) return FieldIssue('duplicate_imei', line: index + 1);
    }
    return null;
  }

  FieldIssue? _patternIssue(String value) {
    final source = pattern;
    if (source == null) return null;
    try {
      return RegExp(source).hasMatch(value) ? null : const FieldIssue('pattern');
    } on FormatException {
      // A pattern this engine cannot read is left to the API.
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is OrderField &&
      other.key == key &&
      other.label == label &&
      other.type == type &&
      other.required == required &&
      other.options.length == options.length &&
      other.options.indexed.every((choice) => options[choice.$1] == choice.$2) &&
      other.isMainInput == isMainInput &&
      other.pattern == pattern;

  @override
  int get hashCode => Object.hash(key, label, type, required, Object.hashAll(options), isMainInput, pattern);
}

/// The `inputs` of an order request: every field that holds something, by its key.
Map<String, String> orderInputs(Iterable<OrderField> fields, Map<String, String> typed) => {
  for (final field in fields) field.key: ?field.sent(typed[field.key] ?? ''),
};

/// Every problem of a form at once, by field key; empty when nothing stands in the way.
Map<String, FieldIssue> checkOrderFields(Iterable<OrderField> fields, Map<String, String> typed) => {
  for (final field in fields) field.key: ?field.check(typed[field.key] ?? ''),
};
