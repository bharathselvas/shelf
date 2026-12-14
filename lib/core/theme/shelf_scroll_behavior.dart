import 'package:flutter/material.dart';

/// iOS scrolling everywhere: rubber-band overscroll instead of the Android
/// stretch/glow, and a thin auto-hiding scrollbar.
///
/// `MaterialScrollBehavior` picks physics from the *host* platform, not from
/// `ThemeData.platform`, so the iOS feel has to be asked for here as well.
class ShelfScrollBehavior extends MaterialScrollBehavior {
  const ShelfScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
