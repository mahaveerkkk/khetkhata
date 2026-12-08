import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../shared/providers/accounting_providers.dart';
import '../../../../shared/providers/database_provider.dart';

class AddFarmDialog extends ConsumerStatefulWidget {
  const AddFarmDialog({super.key, this.existingFarm});

  final Farm? existingFarm;

  static Future<int?> show(BuildContext context, {Farm? existingFarm}) {
    return showDialog<int>(
      context: context,
      builder: (_) => AddFarmDialog(existingFarm: existingFarm),
    );
  }

  @override
  ConsumerState<AddFarmDialog> createState() => _AddFarmDialogState();
}

class _AddFarmDialogState extends ConsumerState<AddFarmDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _areaCtrl;
  late final TextEditingController _locationCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existingFarm?.name ?? '');
    _areaCtrl = TextEditingController(
      text: widget.existingFarm?.areaText ?? '',
    );
    _locationCtrl = TextEditingController(
      text: widget.existingFarm?.location ?? '',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _areaCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    try {
      final repo = ref.read(accountingRepositoryProvider);
      int id;
      if (widget.existingFarm != null) {
        await repo.updateFarm(
          id: widget.existingFarm!.id,
          name: _nameCtrl.text,
          areaText: _areaCtrl.text,
          location: _locationCtrl.text,
        );
        id = widget.existingFarm!.id;
      } else {
        id = await repo.createFarm(
          name: _nameCtrl.text,
          areaText: _areaCtrl.text,
          location: _locationCtrl.text,
        );
      }
      invalidateLedger(ref);
      if (mounted) Navigator.of(context).pop(id);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingFarm != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Farm' : 'Add New Farm (नया खेत)'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Farm Name *',
                  hintText: 'e.g. Purab Wala Khet',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter farm name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _areaCtrl,
                decoration: const InputDecoration(
                  labelText: 'Area (Optional)',
                  hintText: 'e.g. 5 Bigha / 2 Acre',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _locationCtrl,
                decoration: const InputDecoration(
                  labelText: 'Village / Location (Optional)',
                  hintText: 'e.g. Rampur',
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
          child: Text(isEdit ? 'Update' : 'Create Farm'),
        ),
      ],
    );
  }
}
