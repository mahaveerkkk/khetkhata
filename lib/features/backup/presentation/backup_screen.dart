import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_confirm_dialog.dart';
import '../../../shared/providers/accounting_providers.dart';
import '../../../shared/providers/database_provider.dart';
import '../services/backup_service.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;
  String? _statusMessage;
  bool _isError = false;

  Future<void> _exportBackup() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final db = ref.read(appDatabaseProvider);
      final file = await BackupService(db).exportBackupFile();
      await Share.shareXFiles([XFile(file.path)], subject: 'KhetKhata Backup');
      setState(() {
        _statusMessage = 'Backup exported to ${file.path}';
        _isError = false;
      });
    } catch (e) {
      setState(() {
        _statusMessage = 'Export failed: $e';
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (result == null || result.files.single.path == null) {
        setState(() => _busy = false);
        return;
      }

      final file = File(result.files.single.path!);
      final rawJson = await file.readAsString();
      final db = ref.read(appDatabaseProvider);
      final service = BackupService(db);

      // Validate before asking for confirmation
      service.validateBackupJson(rawJson);

      if (!mounted) return;
      final confirmed = await AppConfirmDialog.show(
        context,
        title: 'Restore Backup?',
        message: 'Restoring this backup will replace all current farms, expenses, cash transactions, people, and loans on this device. This cannot be undone.',
        confirmLabel: 'Restore & Overwrite',
        isDestructive: true,
      );

      if (!confirmed) {
        setState(() => _busy = false);
        return;
      }

      await service.restoreFromJsonString(rawJson);
      invalidateLedger(ref);
      setState(() {
        _statusMessage = 'Backup restored successfully!';
        _isError = false;
      });
    } catch (e) {
      setState(() {
        _statusMessage = e.toString();
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: AppColors.primary),
                    SizedBox(width: 10),
                    Text(
                      'Offline Data Safety',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'All your KhetKhata records stay privately on your device. Export a backup file anytime to keep a copy on Google Drive, WhatsApp, or SD card.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _exportBackup,
                    icon: const Icon(Icons.upload_file_outlined),
                    label: const Text('Export Backup (.json)'),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _restoreBackup,
                    icon: const Icon(Icons.restore_outlined),
                    label: const Text('Restore from Backup'),
                  ),
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 14),
            AppCard(
              backgroundColor: _isError
                  ? AppColors.expenseSoft
                  : AppColors.successSoft,
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  color: _isError ? AppColors.expense : AppColors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
