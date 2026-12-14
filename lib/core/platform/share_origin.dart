import 'package:flutter/widgets.dart';

/// The on-screen rectangle of the widget at [context], in global coordinates.
///
/// iPadOS presents the share sheet as a popover and needs an anchor: without
/// `sharePositionOrigin`, share_plus either throws or silently shows nothing on
/// iPad. Pass the context of the control the reader tapped.
Rect? shareOriginOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  final origin = box.localToGlobal(Offset.zero);
  final rect = origin & box.size;
  // A zero-sized anchor is rejected by iOS; treat it as "no anchor".
  return rect.isEmpty ? null : rect;
}
