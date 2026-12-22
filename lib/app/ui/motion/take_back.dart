import 'package:flutter/widgets.dart';

extension TakeBack on ScrollNotification {
  /// Undoes [by] pixels of a scroll before they are drawn, because something around the list moves with the finger instead.
  void takeBack(double by) => context?.findAncestorStateOfType<ScrollableState>()?.position.correctBy(-by);
}
