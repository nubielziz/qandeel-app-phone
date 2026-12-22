import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// A title that TalkBack finds when it goes from heading to heading. Android knows one only by its level.
class Heading extends StatelessWidget {
  const Heading(this.child, {super.key, this.live = false, this.label, this.apart = true})
    : _level = 2,
      _namesPage = false,
      onClose = null;

  /// The title of a page, which is read out when the page opens.
  const Heading.page(this.child, {super.key, this.live = false, this.label, this.apart = true})
    : _level = 1,
      _namesPage = true,
      onClose = null;

  /// The title of a sheet. [onClose] is offered on it, where nothing else closes the sheet.
  const Heading.sheet(this.child, {super.key, this.onClose})
    : _level = 1,
      _namesPage = false,
      live = false,
      label = null,
      apart = true;

  final Widget child;

  /// Whether it is read out when it changes by itself.
  final bool live;

  /// What is read in place of [child].
  final String? label;

  /// Whether it is a stop of its own. Not so among words that are read out together: they are the heading then.
  final bool apart;

  final VoidCallback? onClose;
  final int _level;
  final bool _namesPage;

  @override
  Widget build(BuildContext context) {
    final onRefresh = _namesPage ? RefreshOffer._of(context) : null;
    final actions = {
      if (onRefresh != null) const CustomSemanticsAction(label: 'Refresh'): () => unawaited(onRefresh()),
      const CustomSemanticsAction(label: 'Close'): ?onClose,
    };
    return Semantics(
      container: apart,
      header: true,
      headingLevel: _level,
      namesRoute: _namesPage ? true : null,
      liveRegion: live ? true : null,
      label: label,
      excludeSemantics: label != null,
      customSemanticsActions: actions.isEmpty ? null : actions,
      child: child,
    );
  }
}

/// Brings the refresh of a page's list to its [Heading.page], wherever both stand: TalkBack shows actions only for the
/// element that has its focus, which a list never has.
class RefreshOffer extends StatefulWidget {
  const RefreshOffer({required this.child, super.key});

  final Widget child;

  static RefreshOfferState? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_RefreshScope>()?.state;

  static AsyncCallback? _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RefreshScope>()?.onRefresh;

  @override
  State<RefreshOffer> createState() => RefreshOfferState();
}

class RefreshOfferState extends State<RefreshOffer> {
  AsyncCallback? _onRefresh;

  void offer(AsyncCallback onRefresh) => _afterFrame(() => _onRefresh = onRefresh);

  void withdraw(AsyncCallback onRefresh) => _afterFrame(() {
    if (_onRefresh == onRefresh) _onRefresh = null;
  });

  /// The title can be built before the list.
  void _afterFrame(VoidCallback change) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) setState(change);
  });

  @override
  Widget build(BuildContext context) => _RefreshScope(state: this, onRefresh: _onRefresh, child: widget.child);
}

class _RefreshScope extends InheritedWidget {
  const _RefreshScope({required this.state, required this.onRefresh, required super.child});

  final RefreshOfferState state;
  final AsyncCallback? onRefresh;

  @override
  bool updateShouldNotify(_RefreshScope old) => old.onRefresh != onRefresh;
}
