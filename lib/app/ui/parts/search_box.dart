import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:material_ui/material_ui.dart';

/// The box that finds an entry of a list on the same page. The search of the shop has a page of its own.
class SearchBox extends StatelessWidget {
  const SearchBox({required this.controller, required this.hint, required this.onChanged, super.key});

  /// How long somebody has to stop typing before the API is asked.
  static const typingPause = Duration(milliseconds: 300);

  final TextEditingController controller;

  /// Also its name for a screen reader.
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: colors.outline,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: colors.navigationLine, spreadRadius: 1)],
      ),
      child: Row(
        children: [
          AppIcon(LucideIcons.search, size: 19, color: colors.inkFaint),
          const SizedBox(width: 10),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: Semantics(
                label: hint,
                child: TextField(
                  controller: controller,
                  autocorrect: false,
                  textInputAction: TextInputAction.search,
                  style: AppType.input.copyWith(color: colors.ink, fontWeight: FontWeight.w400),
                  cursorWidth: 2,
                  onChanged: onChanged,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    // The name of the box says it already.
                    hint: ExcludeSemantics(
                      child: Text(
                        hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.input.copyWith(color: colors.inkFaint, fontWeight: FontWeight.w400),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => controller.text.isEmpty
                ? const SizedBox(width: 14)
                : AppIconButton(
                    LucideIcons.x,
                    label: 'Clear',
                    size: 19,
                    color: colors.inkFaint,
                    onTap: () {
                      controller.clear();
                      onChanged('');
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
