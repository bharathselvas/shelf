import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../constants/app_spacing.dart';
import '../theme/app_icons.dart';
import '../theme/shelf_colors.dart';

/// An iOS page with a Large Title that collapses into a translucent inline
/// navigation bar as the content scrolls, plus the back chevron and swipe-back
/// gesture when the page was pushed.
///
/// Give it [slivers] for a list-like page, or a single [child] for a page that
/// is one column of content.
class ShelfLargeTitlePage extends StatelessWidget {
  const ShelfLargeTitlePage({
    super.key,
    required this.title,
    this.previousPageTitle,
    this.trailing,
    this.slivers,
    this.child,
    this.backgroundColor,
    this.onRefresh,
  }) : assert(
         (slivers == null) != (child == null),
         'Provide exactly one of slivers or child.',
       );

  final String title;

  /// Shown beside the back chevron ("‹ Profile"), as iOS does.
  final String? previousPageTitle;

  /// Bar buttons on the right.
  final Widget? trailing;

  final List<Widget>? slivers;
  final Widget? child;
  final Color? backgroundColor;

  /// Enables iOS pull-to-refresh.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final background = backgroundColor ?? c.surfaceCanvas;
    return Scaffold(
      backgroundColor: background,
      body: CustomScrollView(
        slivers: [
          ShelfSliverNavBar(
            title: title,
            leading: canPop
                ? _BackButton(previousPageTitle: previousPageTitle)
                : null,
            trailing: trailing,
          ),
          if (onRefresh != null)
            CupertinoSliverRefreshControl(onRefresh: onRefresh),
          ...?slivers,
          if (child != null) SliverToBoxAdapter(child: child),
          SliverToBoxAdapter(
            child: SizedBox(
              height: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
            ),
          ),
        ],
      ),
    );
  }
}

/// The collapsing iOS Large Title bar, in Shelf's colours.
///
/// The bar's height is fixed by iOS metrics, so its text scale is capped (as
/// UIKit caps navigation-bar text): at 200% an uncapped 34pt title would be
/// clipped top and bottom. Content below the bar scales freely.
class ShelfSliverNavBar extends StatelessWidget {
  const ShelfSliverNavBar({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
    this.showBorder = true,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;

  /// The hairline under the bar. Off where the content below already starts
  /// with its own clear edge (the Shelf's search field).
  final bool showBorder;

  static const double maxTextScale = 1.25;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: maxTextScale,
      child: CupertinoSliverNavigationBar(
        largeTitle: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        automaticallyImplyLeading: false,
        automaticallyImplyTitle: false,
        transitionBetweenRoutes: false,
        leading: leading,
        trailing: trailing,
        backgroundColor: c.navigationGlass,
        border: showBorder
            ? Border(
                bottom: BorderSide(color: c.border, width: AppSpacing.hairline),
              )
            : null,
        stretch: true,
      ),
    );
  }
}

/// The iOS back button: a chevron, optionally followed by the previous page's
/// title, in the tint colour.
class _BackButton extends StatelessWidget {
  const _BackButton({this.previousPageTitle});

  final String? previousPageTitle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: 'Back',
      excludeSemantics: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(AppSpacing.minTap, AppSpacing.minTap),
        onPressed: () => Navigator.maybePop(context),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.back, color: c.primary, size: 26),
            if (previousPageTitle != null)
              Flexible(
                child: Text(
                  previousPageTitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.primary, fontSize: 17),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
