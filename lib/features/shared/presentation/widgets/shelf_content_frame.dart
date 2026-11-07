import 'package:flutter/material.dart';

/// Keeps reading content centered and comfortably measured on wide windows.
class ShelfContentFrame extends StatelessWidget {
  final double maxWidth;
  final Widget child;

  const ShelfContentFrame({
    super.key,
    this.maxWidth = 680,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}
