import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/app_spacing.dart';
import '../theme/shelf_colors.dart';
import '../widgets/shelf_grouped_list.dart';
import 'update_controller.dart';

/// Sits above the tab bar while a newer release is waiting to be installed.
/// Takes no space otherwise.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final updates = UpdateScope.maybeOf(context);
    final manifest = updates?.manifest;
    if (updates == null || manifest == null) return const SizedBox.shrink();

    final downloading = updates.phase == UpdatePhase.downloading;
    final subtitle = switch (updates.phase) {
      UpdatePhase.downloading =>
        'Downloading… ${(updates.progress * 100).floor()}%',
      UpdatePhase.needsPermission =>
        'Allow Shelf to install updates, then tap again.',
      UpdatePhase.failed => updates.message,
      _ => null,
    };
    final action = switch (updates.phase) {
      UpdatePhase.needsPermission => 'Allow',
      UpdatePhase.failed => 'Retry',
      _ => 'Update',
    };

    return ShelfGroupedSection(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        0,
        AppSpacing.screenPadding,
        AppSpacing.sm,
      ),
      children: [
        ShelfGroupedRow(
          title: 'Shelf ${manifest.versionName} is available',
          subtitle: subtitle,
          value: downloading ? null : action,
          valueColor: context.c.primary,
          onTap: downloading ? null : () => unawaited(updates.update()),
        ),
        if (downloading) LinearProgressIndicator(value: updates.progress),
      ],
    );
  }
}
