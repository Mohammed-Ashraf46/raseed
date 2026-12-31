import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../data/models/app_models.dart';

Future<AppUser?> showRepFormModal({
  required BuildContext context,
  AppUser? existingRep,
}) {
  return showAdaptiveModal<AppUser>(
    context: context,
    title: existingRep == null ? 'إضافة مندوب جديد' : 'تعديل بيانات المندوب',
    builder: (_) => _RepFormBody(existingRep: existingRep),
  );
}

class _RepFormBody extends ConsumerStatefulWidget {
  const _RepFormBody({this.existingRep});

  final AppUser? existingRep;

  @override
  ConsumerState<_RepFormBody> createState() => _RepFormBodyState();
}

class _RepFormBodyState extends ConsumerState<_RepFormBody> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _pinController;
  late bool _isActive;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final rep = widget.existingRep;
    _nameController = TextEditingController(text: rep?.name ?? '');
    _phoneController = TextEditingController(text: rep?.phone ?? '');
    _pinController = TextEditingController(text: rep?.pin ?? '0000');
    _isActive = rep?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      final repo = ref.read(raseedRepositoryProvider);
      final saved = await repo.upsertRepUser(
        id: widget.existingRep?.id,
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        pin: _pinController.text.trim(),
        isActive: _isActive,
      );
      ref.invalidate(allUsersProvider);
      invalidateAllOperationalProviders(ref);
      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'اسم المندوب *',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'أدخل اسم المندوب' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'رقم التليفون',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _pinController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'رمز الدخول السريع (PIN)',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
          ),
          if (widget.existingRep != null) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('حساب المندوب نشط'),
              value: _isActive,
              onChanged: (val) => setState(() => _isActive = val),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('إلغاء'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: const Icon(Icons.save_rounded),
                  label: Text(
                    widget.existingRep == null
                        ? 'إضافة المندوب والمخزن'
                        : 'حفظ التعديلات',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
