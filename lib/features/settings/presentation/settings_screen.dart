import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_assets.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../data/models/app_models.dart';
import 'rep_form_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  List<File> _backups = [];
  bool _busyBackup = false;
  String? _dbPath;

  @override
  void initState() {
    super.initState();
    _loadBackups();
  }

  Future<void> _loadBackups() async {
    final db = ref.read(appDatabaseProvider);
    final path = await db.getDatabaseFilePath();
    if (path != ':memory:') {
      final list = await db.listBackups();
      if (mounted) {
        setState(() {
          _dbPath = path;
          _backups = list;
        });
      }
    } else if (mounted) {
      setState(() => _dbPath = ':memory:');
    }
  }

  Future<void> _exportBackup() async {
    setState(() => _busyBackup = true);
    try {
      final db = ref.read(appDatabaseProvider);
      final dest = await db.exportBackup();
      await _loadBackups();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تم تصدير النسخة الاحتياطية: ${p.basename(dest)}'),
          action: SnackBarAction(
            label: 'نسخ المسار',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: dest));
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.danger,
            content: Text('تعذر تصدير النسخة: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyBackup = false);
      }
    }
  }

  Future<void> _showRestoreModal() async {
    final pathController = TextEditingController();
    await showAdaptiveModal<void>(
      context: context,
      title: 'استعادة نسخة احتياطية',
      builder: (modalContext) {
        final theme = Theme.of(modalContext);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'تنبيه: استعادة النسخة ستستبدل البيانات الحالية بالكامل.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_backups.isNotEmpty) ...[
              Text(
                'النسخ المحفوظة محلياً:',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              ..._backups.map((file) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: theme.dividerColor),
                    ),
                    leading: const Icon(Icons.storage_rounded),
                    title: Text(
                      p.basename(file.path),
                      style: theme.textTheme.bodyMedium,
                    ),
                    trailing: const Icon(Icons.restore_rounded),
                    onTap: () async {
                      Navigator.of(modalContext).pop();
                      await _restoreFromPath(file.path);
                    },
                  ),
                );
              }),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: pathController,
              decoration: const InputDecoration(
                labelText: 'أو أدخل مسار ملف .db يدوياً',
                prefixIcon: Icon(Icons.folder_open_rounded),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(modalContext).pop(),
                    child: const Text('إلغاء'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () async {
                      final path = pathController.text.trim();
                      if (path.isEmpty) return;
                      Navigator.of(modalContext).pop();
                      await _restoreFromPath(path);
                    },
                    icon: const Icon(Icons.restore_rounded),
                    label: const Text('استعادة'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
    pathController.dispose();
  }

  Future<void> _restoreFromPath(String path) async {
    setState(() => _busyBackup = true);
    try {
      final db = ref.read(appDatabaseProvider);
      await db.restoreBackup(path);
      ref.invalidate(allUsersProvider);
      invalidateAllOperationalProviders(ref);
      await _loadBackups();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('تمت استعادة قاعدة البيانات بنجاح.'),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.danger,
            content: Text('فشلت الاستعادة: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyBackup = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final usersAsync = ref.watch(allUsersProvider);
    final currentUser = ref.watch(currentUserProvider).valueOrNull;
    final theme = Theme.of(context);

    final allUsers = usersAsync.valueOrNull ?? const [];
    final reps = allUsers.where((u) => u.role == UserRole.rep).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات والنسخ الاحتياطي')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: theme.dividerColor),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(15),
                            child: Image.asset(
                              AppAssets.appIcon,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'رصيد',
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'v1.0.0',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'إدارة المخزون، عُهد المناديب، وحسابات العملاء',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: SwitchListTile(
                    secondary: Icon(
                      themeMode == ThemeMode.dark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      color: AppColors.primary,
                    ),
                    title: const Text('الوضع الداكن'),
                    subtitle: Text(
                      themeMode == ThemeMode.dark ? 'مفعل' : 'الوضع الفاتح مفعل',
                    ),
                    value: themeMode == ThemeMode.dark,
                    onChanged: (dark) {
                      ref.read(themeModeProvider.notifier).state =
                          dark ? ThemeMode.dark : ThemeMode.light;
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.group_rounded,
                              color: AppColors.info,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'إدارة المناديب (${reps.length})',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            if (currentUser?.role == UserRole.admin)
                              FilledButton.icon(
                                onPressed: () =>
                                    showRepFormModal(context: context),
                                icon: const Icon(Icons.person_add_alt_1_rounded,
                                    size: 18),
                                label: const Text('إضافة مندوب'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (reps.isEmpty)
                          Text(
                            'لا يوجد مناديب مسجلون حالياً.',
                            style: theme.textTheme.bodySmall,
                          )
                        else
                          ...reps.map(
                            (rep) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor:
                                    AppColors.info.withValues(alpha: 0.14),
                                foregroundColor: AppColors.info,
                                child: Text(rep.name.characters.first),
                              ),
                              title: Text(rep.name),
                              subtitle: Text(
                                '${rep.phone.isEmpty ? 'بدون رقم' : rep.phone} • مخزن عهدة تلقائي',
                              ),
                              trailing: currentUser?.role == UserRole.admin
                                  ? IconButton(
                                      tooltip: 'تعديل المندوب',
                                      onPressed: () => showRepFormModal(
                                        context: context,
                                        existingRep: rep,
                                      ),
                                      icon: const Icon(Icons.edit_outlined),
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.backup_rounded,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'النسخ الاحتياطي لقاعدة البيانات',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_dbPath != null)
                          Text(
                            'مسار قاعدة البيانات المحلية: $_dbPath',
                            style: theme.textTheme.bodySmall,
                          ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed: _busyBackup ? null : _exportBackup,
                              icon: const Icon(Icons.download_rounded),
                              label: const Text('تصدير نسخة احتياطية'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busyBackup ? null : _showRestoreModal,
                              icon: const Icon(Icons.restore_rounded),
                              label: Text(
                                'استعادة نسخة (${_backups.length})',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
