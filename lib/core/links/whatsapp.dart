import 'package:meta/meta.dart';

/// A WhatsApp number of the team, read from the way a person wrote it: [digits] go into links, [display] onto the screen.
@immutable
final class WhatsAppNumber {
  const WhatsAppNumber._(this.digits, this.display);

  /// Null unless 8 to 15 digits are left once everything else and the leading zeros (the `00` prefix) are dropped.
  static WhatsAppNumber? tryParse(String? raw) {
    final written = (raw ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    final digits = written.replaceAll(_notDigit, '').replaceFirst(RegExp('^0+'), '');
    if (digits.length < 8 || digits.length > 15) return null;
    // A number written as `+`, digits and spaces keeps its grouping: it is easier to read and to type.
    final grouped = RegExp(r'^\+\d[\d ]*$').hasMatch(written) && written.replaceAll(_notDigit, '') == digits;
    return WhatsAppNumber._(digits, grouped ? written : '+$digits');
  }

  static final _notDigit = RegExp(r'\D');

  final String digits;
  final String display;

  /// Opens a chat with the number. A [message] arrives typed in; the person still sends it.
  Uri chatLink([String? message]) =>
      Uri.parse('https://wa.me/$digits${message == null ? '' : '?text=${Uri.encodeComponent(message)}'}');
}
