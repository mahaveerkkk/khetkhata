import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/date_formatter.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class AddSeasonDialog extends ConsumerStatefulWidget {
  const AddSeasonDialog({super.key, required this.farmId});

  final int farmId;

  static Future<int?> show(BuildContext context, {required int farmId}) {
    return showDialog<int>(
      context: context,
      builder: (_) => AddSeasonDialog(farmId: farmId),
    );
  }

  @override
  ConsumerState<AddSeasonDialog> createState() => _AddSeasonDialogState();
}

class _AddSeasonDialogState extends ConsumerState<AddSeasonDialog> {
  final _formKey = GlobalKey<FormState>();
  final _cropCtrl = TextEditingController();
  final _seasonCtrl = TextEditingController();
  DateTime? _sowingDate;
  bool _saving = false;

  @override
  void dispose() {
    _cropCtrl.dispose();
    _seasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final crop = _cropCtrl.text.trim();
      final season = _seasonCtrl.text.trim();
      final displayName = '$crop $season';
      final id = await ref
          .read(accountingRepositoryProvider)
          .createSeason(
            farmId: widget.farmId,
            name: displayName,
            cropName: crop,
            startDate: _sowingDate,
          );
      invalidateLedger(ref);
      if (mounted) Navigator.of(context).pop(id);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('+ नई फसल (New Crop Cycle)'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _cropCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Crop Name *',
                  hintText: 'e.g. Wheat / Paddy / Sugarcane',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter crop name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _seasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Season / Year *',
                  hintText: 'e.g. 2026–27 or Kharif 2027',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Enter season or year'
                    : null,
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _sowingDate ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _sowingDate = picked);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Sowing Date (Optional)',
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _sowingDate != null
                            ? DateFormatter.short(_sowingDate!)
                            : 'Select date',
                      ),
                      const Icon(Icons.calendar_today_outlined, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: const Text('Start Crop'),
        ),
      ],
    );
  }
}
