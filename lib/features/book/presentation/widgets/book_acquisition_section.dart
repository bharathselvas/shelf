import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/theme/shelf_colors.dart';
import '../../../../domain/models/book.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/shelf_dialogs.dart';

const _builtInSources = ['Bought', 'Gift', 'Library', 'Borrowed', 'Free'];

typedef AcquisitionDetails = ({
  String source,
  double? price,
  String currency,
  DateTime? acquiredDate,
});

class BookAcquisitionSection extends StatelessWidget {
  final Book book;
  final List<String> customSources;
  final ValueChanged<AcquisitionDetails> onSave;

  const BookAcquisitionSection({
    super.key,
    required this.book,
    required this.customSources,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final parts = <String>[book.source];
    if (book.price != null) {
      parts.add(
        NumberFormat.simpleCurrency(name: book.currency).format(book.price),
      );
    }
    if (book.acquiredDate != null) {
      parts.add(DateFormat.MMMd().format(book.acquiredDate!));
    }
    return Card(
      color: c.bookDetailSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        onTap: () => _edit(context),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WHERE DID YOU GET THIS?',
                      style: AppTextStyles.labelMedium.copyWith(
                        color: c.inkTertiary,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      parts.join(' · '),
                      style: AppTextStyles.bodyMedium.copyWith(color: c.ink),
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.pencil, color: c.inkSecondary, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context) async {
    final result = await showModalBottomSheet<AcquisitionDetails>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          AcquisitionEditorSheet(book: book, customSources: customSources),
    );
    if (result != null) onSave(result);
  }
}

/// Reusable source selector. Custom sources are kept as reader-owned strings.
class SourcePicker extends StatelessWidget {
  final String selected;
  final List<String> customSources;
  final ValueChanged<String> onSelected;
  final VoidCallback onAddSource;

  const SourcePicker({
    super.key,
    required this.selected,
    required this.customSources,
    required this.onSelected,
    required this.onAddSource,
  });

  @override
  Widget build(BuildContext context) {
    final sources = <String>{
      ..._builtInSources,
      ...customSources.where((source) => !_builtInSources.contains(source)),
    };
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        for (final source in sources)
          ChoiceChip(
            label: Text(source),
            selected: selected == source,
            onSelected: (_) => onSelected(source),
          ),
        ActionChip(
          avatar: const Icon(AppIcons.add, size: 18),
          label: const Text('Add source'),
          onPressed: onAddSource,
        ),
      ],
    );
  }
}

class AcquisitionEditorSheet extends StatefulWidget {
  final Book book;
  final List<String> customSources;

  const AcquisitionEditorSheet({
    super.key,
    required this.book,
    required this.customSources,
  });

  @override
  State<AcquisitionEditorSheet> createState() => _AcquisitionEditorSheetState();
}

class _AcquisitionEditorSheetState extends State<AcquisitionEditorSheet> {
  late String _source;
  late String _currency;
  late DateTime? _date;
  late bool _customPaid;
  late final TextEditingController _price;
  final TextEditingController _newSource = TextEditingController();
  String? _error;

  bool get _isBought => _source == 'Bought';
  bool get _isCustom =>
      !_builtInSources.contains(_source) && _source.trim().isNotEmpty;
  bool get _showPrice => _isBought || (_isCustom && _customPaid);
  bool get _showDate => _isBought || (_isCustom && _customPaid);

  @override
  void initState() {
    super.initState();
    _source = widget.book.source;
    _currency =
        widget.book.price == null &&
            widget.book.acquiredDate == null &&
            widget.book.source == 'Bought'
        ? _deviceCurrency()
        : widget.book.currency;
    _date =
        widget.book.acquiredDate ??
        (widget.book.source == 'Bought' ? DateTime.now() : null);
    _customPaid = widget.book.price != null;
    _price = TextEditingController(text: widget.book.price?.toString() ?? '');
  }

  @override
  void dispose() {
    _price.dispose();
    _newSource.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg + bottomInset,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Where did you get this?',
                style: AppTextStyles.headlineMedium.copyWith(color: c.ink),
              ),
              const SizedBox(height: AppSpacing.md),
              SourcePicker(
                selected: _source,
                customSources: widget.customSources,
                onSelected: (source) => setState(() {
                  if (source == 'Bought' && _source != 'Bought') {
                    if (widget.book.price == null && _price.text.isEmpty) {
                      _currency = _deviceCurrency();
                    }
                    _date ??= DateTime.now();
                  }
                  _source = source;
                  _error = null;
                }),
                onAddSource: _addSource,
              ),
              if (_isCustom) ...[
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Paid something?'),
                  value: _customPaid,
                  onChanged: (value) => setState(() => _customPaid = value),
                ),
              ],
              if (_showPrice) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 92,
                      child: DropdownButtonFormField<String>(
                        initialValue: _currency,
                        decoration: const InputDecoration(
                          labelText: 'Currency',
                        ),
                        items: {..._currencyChoices, _currency}.map((code) {
                          return DropdownMenuItem(
                            value: code,
                            child: Text(code),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) setState(() => _currency = value);
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}$'),
                          ),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Price (optional)',
                          prefixText: _currencySymbol(_currency),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_showDate) ...[
                const SizedBox(height: AppSpacing.sm),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Acquired'),
                  subtitle: Text(
                    _date == null
                        ? 'Add a date'
                        : DateFormat.yMMMd().format(_date!),
                  ),
                  trailing: Wrap(
                    spacing: AppSpacing.xs,
                    children: [
                      if (_date != null)
                        TextButton(
                          onPressed: () => setState(() => _date = null),
                          child: const Text('Clear'),
                        ),
                      TextButton(
                        onPressed: _pickDate,
                        child: Text(_date == null ? 'Choose' : 'Change'),
                      ),
                    ],
                  ),
                  onTap: _pickDate,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _error!,
                  style: AppTextStyles.bodySmall.copyWith(color: c.danger),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Save details'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addSource() async {
    final source = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add a source'),
        content: TextField(
          controller: _newSource,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Source name'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _newSource.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final normalized = source?.trim();
    if (normalized == null || normalized.isEmpty || !mounted) return;
    setState(() {
      _newSource.clear();
      _source = normalized;
      _error = null;
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showShelfDatePicker(
      context,
      initial: _date ?? now,
      minimum: DateTime(1900),
      // A pre-order can arrive a little in the future.
      maximum: DateTime(now.year + 1, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  void _save() {
    final price = _showPrice && _price.text.trim().isNotEmpty
        ? double.tryParse(_price.text.trim())
        : null;
    if (_showPrice &&
        _price.text.trim().isNotEmpty &&
        (price == null || !price.isFinite || price < 0)) {
      setState(() => _error = 'Enter a valid non-negative price.');
      return;
    }
    Navigator.pop<AcquisitionDetails>(context, (
      source: _source,
      price: price,
      currency: _currency,
      acquiredDate: _showDate ? _date : null,
    ));
  }
}

const _currencyChoices = ['USD', 'EUR', 'GBP', 'INR', 'CAD', 'AUD', 'JPY'];

String _deviceCurrency() {
  final locale = WidgetsBinding.instance.platformDispatcher.locale;
  try {
    return NumberFormat.simpleCurrency(locale: locale.toString())
            .currencyName ??
        'USD';
  } on ArgumentError {
    return 'USD';
  }
}

String _currencySymbol(String code) {
  try {
    return NumberFormat.simpleCurrency(name: code).currencySymbol;
  } on ArgumentError {
    return '$code ';
  }
}
