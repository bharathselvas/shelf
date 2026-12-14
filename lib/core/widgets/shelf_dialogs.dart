import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Tooltip;

import '../platform/haptics.dart';

/// Asks the reader to confirm an action, as an iOS alert.
///
/// Shelf's rule is that destructive actions confirm first and say what they
/// cost, so [message] should name what is lost ("This cannot be undone.").
/// When [destructive] the confirm button is red and Cancel is the bold,
/// default action, exactly as iOS weights a destructive alert.
///
/// Resolves to `true` only when the reader chose [confirmLabel]; dismissing
/// the alert any other way is a "no".
Future<bool> showShelfConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = true,
}) async {
  if (destructive) Haptics.light();
  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Text(title),
      content: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(message),
      ),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: destructive,
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(cancelLabel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: destructive,
          isDefaultAction: !destructive,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// One choice in [showShelfActions].
class ShelfAction<T> {
  const ShelfAction(this.value, this.label, {this.destructive = false});

  final T value;
  final String label;

  /// Drawn in red, as iOS marks an action that removes something.
  final bool destructive;
}

/// Offers a set of actions as an iOS action sheet, with a separate Cancel.
///
/// Resolves to the chosen action's value, or `null` when cancelled. A
/// destructive choice here only *selects* the action: the caller still
/// confirms it with [showShelfConfirm] before anything is lost.
Future<T?> showShelfActions<T>(
  BuildContext context, {
  String? title,
  String? message,
  required List<ShelfAction<T>> actions,
}) {
  return showCupertinoModalPopup<T>(
    context: context,
    useRootNavigator: true,
    builder: (sheetContext) => CupertinoActionSheet(
      title: title == null ? null : Text(title),
      message: message == null ? null : Text(message),
      actions: [
        for (final action in actions)
          CupertinoActionSheetAction(
            isDestructiveAction: action.destructive,
            onPressed: () => Navigator.of(sheetContext).pop(action.value),
            child: Text(action.label),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.of(sheetContext).pop(),
        child: const Text('Cancel'),
      ),
    ),
  );
}

/// An iOS "More" (•••) bar button that offers [actions] as an action sheet.
class ShelfMoreButton<T> extends StatelessWidget {
  const ShelfMoreButton({
    super.key,
    required this.tooltip,
    required this.actions,
    required this.onSelected,
    this.title,
    this.color,
    this.size = 24,
  });

  final String tooltip;

  /// Built when pressed, so the list reflects the latest state.
  final List<ShelfAction<T>> Function() actions;
  final ValueChanged<T> onSelected;
  final String? title;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size.square(44),
          onPressed: () async {
            final picked = await showShelfActions<T>(
              context,
              title: title,
              actions: actions(),
            );
            if (picked != null) onSelected(picked);
          },
          child: Icon(
            CupertinoIcons.ellipsis_circle,
            size: size,
            color: color ?? CupertinoTheme.of(context).primaryColor,
          ),
        ),
      ),
    );
  }
}

/// An iOS wheel date (or time) picker in a bottom popup with Cancel / Done.
///
/// [initial] is clamped into [minimum]…[maximum] (the wheel asserts on an
/// out-of-range start). Resolves to the picked value on Done, `null` on
/// Cancel or a tap outside.
Future<DateTime?> showShelfDatePicker(
  BuildContext context, {
  required DateTime initial,
  DateTime? minimum,
  DateTime? maximum,
  CupertinoDatePickerMode mode = CupertinoDatePickerMode.date,
}) {
  var value = initial;
  if (minimum != null && value.isBefore(minimum)) value = minimum;
  if (maximum != null && value.isAfter(maximum)) value = maximum;
  return showCupertinoModalPopup<DateTime>(
    context: context,
    useRootNavigator: true,
    builder: (popupContext) {
      final background = CupertinoColors.systemBackground.resolveFrom(
        popupContext,
      );
      return Container(
        color: background,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.of(popupContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  const Spacer(),
                  CupertinoButton(
                    onPressed: () {
                      Haptics.selection();
                      Navigator.of(popupContext).pop(value);
                    },
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              SizedBox(
                height: 216,
                child: CupertinoDatePicker(
                  mode: mode,
                  initialDateTime: value,
                  minimumDate: mode == CupertinoDatePickerMode.time
                      ? null
                      : minimum,
                  maximumDate: mode == CupertinoDatePickerMode.time
                      ? null
                      : maximum,
                  onDateTimeChanged: (picked) => value = picked,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
