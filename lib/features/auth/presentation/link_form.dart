import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/parts/heading.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';

/// What the shop asks of a password, as the note under its box.
const passwordRules =
    'Use 10 to 128 characters with at least 5 different ones. Avoid common words, number sequences and parts of your name or '
    'email.';

/// Why a form was refused, box by box, and what is left to say over its button.
@immutable
final class FormRefusal {
  /// [boxes] are the fields the form shows, in the order they are drawn.
  FormRefusal(this._failure, this.boxes);

  final Failure? _failure;
  final List<String> boxes;

  late final List<FieldFailure> _fields = switch (_failure) {
    ApiFailure(:final fields) || ValidationFailure(:final fields) => fields,
    _ => const [],
  };

  /// The sentence under a box.
  String? operator [](String box) {
    for (final field in _fields) {
      if (field.field == box) return fieldText(field);
    }
    return null;
  }

  /// The first wrong box from above.
  String? get first {
    for (final box in boxes) {
      if (this[box] != null) return box;
    }
    return null;
  }

  /// The failure when it says more than what stands under the boxes.
  Failure? get rest => _fields.isNotEmpty && _fields.every((field) => boxes.contains(field.field)) ? null : _failure;
}

/// The title of a form and what it is for.
class FormTitle extends StatelessWidget {
  const FormTitle({required this.title, required this.text, super.key});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Heading.page(Text(title, style: AppType.largeTitle)),
      const SizedBox(height: 6),
      Text(text, style: AppType.body.copyWith(color: context.colors.inkSoft)),
    ],
  );
}
