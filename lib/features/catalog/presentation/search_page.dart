import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/catalog/application/catalog_controllers.dart';
import 'package:imei_hub/features/catalog/application/search_controllers.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/presentation/search_offers.dart';
import 'package:imei_hub/features/catalog/presentation/search_results.dart';
import 'package:material_ui/material_ui.dart';

/// The search of the shop: suggestions under the field while something is typed, and the services found once it was searched for.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key, this.text = ''});

  /// Already typed when the page opens.
  final String text;

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  late final TextEditingController _text = TextEditingController.fromValue(_typed(widget.text));
  late final FocusNode _focus = FocusNode()..addListener(_onFocus);

  /// The last search that was made, or null before the first one.
  CatalogQuery? _query;

  /// Whether the suggestions are on screen. The results of [_query] wait behind them.
  bool _typing = true;

  SuggestionsController get _box => ref.read(suggestionsProvider.notifier);

  static TextEditingValue _typed(String text) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// The field opens the suggestions each time it takes the focus, first with the page itself. This also asks again after answers
  /// that failed.
  void _onFocus() {
    if (!_focus.hasFocus) return;
    _box.open(_text.text);
    if (!_typing) setState(() => _typing = true);
  }

  void _search(String text) {
    final query = CatalogQuery(search: text);
    if (!query.isSearch) return;
    unawaited(_box.submit(text));
    // The same search once more is another try. Services that are there stay.
    final list = catalogListProvider(query);
    if (query == _query && ref.read(list).hasError) ref.invalidate(list);
    _showResults(query);
  }

  void _showResults(CatalogQuery query) {
    if (_text.text != query.search) _text.value = _typed(query.search);
    _focus.unfocus();
    setState(() {
      _query = query;
      _typing = false;
    });
  }

  /// Puts [text] in the field, to go on typing there. Taking the focus asks for it too.
  void _fill(String text) {
    _text.value = _typed(text);
    if (!_focus.hasFocus) return _focus.requestFocus();
    _box.type(text);
    // The back key puts the keyboard away and leaves the focus in the field.
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
  }

  @override
  Widget build(BuildContext context) {
    // The suggestions live as long as the page, also while the results are on screen.
    ref.listen(suggestionsProvider, (_, _) {});
    final query = _query;
    return PopScope(
      canPop: !_typing || query == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _showResults(query!);
      },
      child: AppPage(
        bar: _SearchBar(
          controller: _text,
          focus: _focus,
          onChanged: _box.type,
          onSubmitted: _search,
          onClear: () => _fill(''),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (query != null)
              Visibility(
                visible: !_typing,
                maintainState: true,
                child: SearchResults(query, key: ValueKey(query), onSearch: _search),
              ),
            if (_typing) SearchOffers(onSearch: _search, onFill: _fill),
          ],
        ),
      ),
    );
  }
}

/// The field in place of a title: back at its start, the camera or a way to clear it at its end.
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focus,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final corners = BorderRadius.circular(28);
    return Padding(
      padding: EdgeInsets.fromLTRB(AppPage.side, MediaQuery.paddingOf(context).top + 2, AppPage.side, 10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(color: colors.over, borderRadius: corners),
        foregroundDecoration: BoxDecoration(
          borderRadius: corners,
          border: Border.all(color: colors.radio, width: 2),
        ),
        child: Row(
          children: [
            AppIconButton(
              LucideIcons.arrowLeft,
              label: 'Back',
              size: 23,
              color: colors.ink,
              onTap: () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Material(
                type: MaterialType.transparency,
                child: Semantics(
                  label: 'Search services',
                  child: TextField(
                    controller: controller,
                    focusNode: focus,
                    autofocus: true,
                    autocorrect: false,
                    textInputAction: TextInputAction.search,
                    style: AppType.input.copyWith(color: colors.ink),
                    cursorWidth: 2,
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                      hintText: 'Search or enter an IMEI',
                      hintStyle: AppType.input.copyWith(color: colors.inkFaint),
                      hintMaxLines: context.largeText ? 2 : 1,
                      maintainHintSize: false,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => controller.text.isEmpty
                  ? AppIconButton(
                      LucideIcons.scanLine,
                      label: 'Scan an IMEI',
                      color: colors.accentInk,
                      onTap: Go.of(context).scan,
                    )
                  : AppIconButton(
                      LucideIcons.x,
                      label: 'Clear the search',
                      size: 21,
                      color: colors.inkSoft,
                      onTap: onClear,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
