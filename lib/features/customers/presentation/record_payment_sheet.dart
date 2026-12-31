import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_modal.dart';
import '../../../core/utils/stock_formatter.dart';

Future<bool?> showRecordPaymentModal({
  required BuildContext context,
  required String customerId,
  required String customerName,
  required double currentBalanceDue,
}) {
  return showAdaptiveModal<bool>(
    context: context,
    title: 'تسجيل دفعة جديدة',
    builder: (_) => _RecordPaymentBody(
      customerId: customerId,
      customerName: customerName,
      currentBalanceDue: currentBalanceDue,
    ),
  );
}

class _RecordPaymentBody extends ConsumerStatefulWidget {
  const _RecordPaymentBody({
    required this.customerId,
    required this.customerName,
    required this.currentBalanceDue,
  });

  final String customerId;
  final String customerName;
  final double currentBalanceDue;

  @override
  ConsumerState<_RecordPaymentBody> createState() => _RecordPaymentBodyState();
}

class _RecordPaymentBodyState extends ConsumerState<_RecordPaymentBody> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  String _paymentMethod = 'cash';
  DateTime _selectedDate = DateTime.now();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.currentBalanceDue > 0) {
      _amountController.text = widget.currentBalanceDue.toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      final now = DateTime.now();
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          now.hour,
          now.minute,
        );
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;

    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    setState(() => _isSaving = true);
    try {
      final db = ref.read(appDatabaseProvider);
      await db.recordCustomerPayment(
        customerId: widget.customerId,
        amount: amount,
        paymentMethod: _paymentMethod,
        collectedByUserId: currentUser.id,
        date: _selectedDate,
        notes: _notesController.text.trim(),
      );

      invalidateAllOperationalProviders(ref);
      ref.invalidate(customerStatementProvider(widget.customerId));

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentUser = ref.watch(currentUserProvider).valueOrNull;

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.customerName,
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  'الرصيد المتبقي الحالي: ${StockFormatter.formatCurrency(widget.currentBalanceDue)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'المبلغ المحصل *',
              suffixText: 'ج.م',
              prefixIcon: Icon(Icons.payments_outlined),
            ),
            validator: (val) {
              final amount = double.tryParse(val?.trim() ?? '');
              if (amount == null || amount <= 0) {
                return 'أدخل مبلغاً أكبر من صفر';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          Text('طريقة الدفع', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'cash', label: Text('كاش')),
              ButtonSegment(value: 'transfer', label: Text('تحويل')),
              ButtonSegment(value: 'wallet', label: Text('محفظة إلكترونية')),
            ],
            selected: {_paymentMethod},
            onSelectionChanged: (sel) =>
                setState(() => _paymentMethod = sel.first),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(
              'تاريخ الدفعة: ${DateFormat('yyyy/MM/dd', 'ar').format(_selectedDate)}',
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _notesController,
            decoration: const InputDecoration(
              labelText: 'ملاحظات (اختياري)',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
          ),
          if (currentUser != null) ...[
            const SizedBox(height: 10),
            Text(
              'سيتم تسجيل التحصيل باسم: ${currentUser.name} (${currentUser.role.arabicLabel})',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('تأكيد التحصيل'),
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
