import 'dart:async';

import 'package:flutter/services.dart';

/// The app's one vocabulary for haptic feedback.
///
/// Every call is fire-and-forget: a haptic that fails (no motor, a desktop
/// test host) must never surface as an error or hold up the action it
/// accompanies. Feature code calls these instead of [HapticFeedback], so the
/// feel stays consistent across screens.
abstract final class Haptics {
  /// A value changed: a segment, a stepper tick, a picker row.
  static void selection() => unawaited(_safe(HapticFeedback.selectionClick));

  /// A light, physical tap: toggles, opening a context menu.
  static void light() => unawaited(_safe(HapticFeedback.lightImpact));

  /// A committed action: starting or ending a session, saving progress.
  static void medium() => unawaited(_safe(HapticFeedback.mediumImpact));

  /// A milestone: finishing a book, reaching a goal.
  static void success() => unawaited(_safe(HapticFeedback.heavyImpact));

  static Future<void> _safe(Future<void> Function() feedback) async {
    try {
      await feedback();
    } catch (_) {
      // Haptics are decoration; never let one break the action it decorates.
    }
  }
}
