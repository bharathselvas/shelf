import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/state/shelf_state.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/platform/haptics.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../core/widgets/shelf_dialogs.dart';
import '../../../../domain/repositories/book_search_key.dart';

/// Where the reader adds their Google Books key, from Settings or from search.
Future<void> showApiKeySheet(BuildContext context, ShelfState shelf) =>
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (_) => _ApiKeySheet(shelf: shelf),
    );

/// Paste, check and save the reader's own Google Books API key.
class _ApiKeySheet extends StatefulWidget {
  const _ApiKeySheet({required this.shelf});

  final ShelfState shelf;

  @override
  State<_ApiKeySheet> createState() => _ApiKeySheetState();
}

class _ApiKeySheetState extends State<_ApiKeySheet> {
  static final Uri _console = Uri.parse(
    'https://console.cloud.google.com/apis/library/books.googleapis.com',
  );
  static final Uri _guide = Uri.parse(
    'https://github.com/bharathselvas/shelf/blob/main/docs/google-books-key.md',
  );

  late final TextEditingController _key = TextEditingController(
    text: widget.shelf.googleBooksApiKey,
  );
  bool _busy = false;
  String? _status;
  bool _statusOk = false;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  void _say(String message, {bool ok = false}) => setState(() {
    _busy = false;
    _status = message;
    _statusOk = ok;
  });

  static String _describe(ApiKeyCheck result) => switch (result) {
    ApiKeyCheck.valid => 'Key works.',
    ApiKeyCheck.invalid => 'Key not valid. Check that you pasted all of it.',
    ApiKeyCheck.notEnabled =>
      'Google refused this key. Enable the Books API and remove any app '
          'restriction.',
    ApiKeyCheck.quotaExceeded =>
      "This key's quota is used up. Try again later.",
    ApiKeyCheck.unreachable => "Couldn't reach Google. Check your connection.",
  };

  Future<ApiKeyCheck> _runCheck() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    return widget.shelf.checkGoogleBooksApiKey(_key.text);
  }

  Future<void> _check() async {
    if (_key.text.trim().isEmpty) return _say('Paste a key first.');
    final result = await _runCheck();
    if (!mounted) return;
    _say(_describe(result), ok: result == ApiKeyCheck.valid);
  }

  Future<void> _save() async {
    final value = _key.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    var message = 'API key saved';
    if (value.isEmpty) {
      if (widget.shelf.googleBooksApiKey.isEmpty) {
        return _say('Paste a key first.');
      }
      final confirmed = await showShelfConfirm(
        context,
        title: 'Remove API key?',
        message: 'Search will use Open Library instead of Google Books.',
        confirmLabel: 'Remove',
      );
      if (!confirmed || !mounted) return;
      message = 'API key removed';
    } else {
      final result = await _runCheck();
      if (!mounted) return;
      if (result == ApiKeyCheck.unreachable) {
        message = 'API key saved without checking it';
      } else if (result != ApiKeyCheck.valid) {
        return _say(_describe(result));
      }
    }
    final saved = await widget.shelf.setGoogleBooksApiKey(value);
    if (!mounted) return;
    if (!saved) return _say('Could not save the key.');
    Haptics.selection();
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(Uri page, String name) async {
    var opened = false;
    try {
      opened = await launchUrl(page, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened && mounted) _say('Could not open $name.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            AppSpacing.lg,
            AppSpacing.screenPadding,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Google Books API key',
                style: AppTextStyles.headlineSmall.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Optional: search already works without a key.\n\n'
                '1. In Google Cloud, create or pick a project.\n'
                '2. Enable the Books API.\n'
                '3. Open Credentials, then Create API key.\n'
                '4. Restrict it to the Books API only, with no app '
                'restriction.\n'
                '5. Paste it below.',
                style: AppTextStyles.caption.copyWith(color: c.inkSecondary),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => _open(_guide, 'the guide'),
                  child: const Text('Read the step-by-step guide'),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => _open(_console, 'Google Cloud Console'),
                  child: const Text('Open Google Cloud Console'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _key,
                enabled: !_busy,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'API key',
                  helperText: 'Stays on this device. Not in backups.',
                ),
              ),
              if (_status != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _status!,
                    style: AppTextStyles.caption.copyWith(
                      color: _statusOk ? c.success : c.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : _check,
                      child: const Text('Check'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _busy ? null : _save,
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator.adaptive(
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
