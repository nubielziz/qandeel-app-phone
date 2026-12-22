import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// For a page that closes by itself, such as after an answer. By then another page can lie over it, and that one stays.
extension LeavingPage on BuildContext {
  /// Whether the page is still open. It lives on for a moment while it leaves.
  bool get isOpenPage => mounted && (ModalRoute.of(this)?.isActive ?? false);

  /// Closes the page or sheet, also from under another one.
  void leavePage() {
    if (!isOpenPage) return;
    final route = ModalRoute.of(this)!;
    route.isCurrent ? Navigator.pop(this) : Navigator.removeRoute(this, route);
  }
}

/// Leaves a page for another one by itself: once, and only while the page is the one on screen. A page that is covered meanwhile
/// leaves as soon as it is seen again.
mixin LeavesOnce<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  VoidCallback? _way;
  bool _left = false;

  /// Whether the page is on its way out, so that it keeps what it shows until it is covered.
  bool get hasLeft => _left;

  void leave(VoidCallback way) {
    if (_left) return;
    _way = way;
    _leave();
  }

  /// The page it led to was closed, so this one is there again and can leave once more.
  void stay() => _left = false;

  // A state can arrive while the page is being built, when nothing may be opened.
  void _leave() => scheduleMicrotask(() {
    final way = _way;
    if (way == null || !mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _way = null;
    _left = true;
    way();
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Called again when a page above this one closes.
    ModalRoute.isCurrentOf(context);
    if (_way != null) _leave();
  }
}
