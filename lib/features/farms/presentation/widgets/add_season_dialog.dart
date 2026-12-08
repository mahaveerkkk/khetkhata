import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  final _nameCtrl = TextEditingController();
  final _cropCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _cropCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);
    try {
      final id = await ref
          .read(accountingRepositoryProvider)
          .createSeason(
            farmId: widget.farmId,
            name: _nameCtrl.text,
            cropName: _cropCtrl.text,
            startDate: DateTime.now(),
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
      title: const Text('New Crop Season'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Season Name *',
                hintText: 'e.g. Wheat 2026–27',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter season name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _cropCtrl,
              decoration: const InputDecoration(
                labelText: 'Crop (Optional)',
                hintText: 'e.g. Wheat / Sugarcane',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: const Text('Add Season'),
        ),
      ],
    );
  }
}
