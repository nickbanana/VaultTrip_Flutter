import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/vault_schema.dart';

/// 記一筆花費的對話框：金額（必填）與品項（選填）。取消回傳 null。
Future<({double amount, String label})?> showExpenseDialog(
  BuildContext context,
  ExpenseSchema schema,
) => showDialog<({double amount, String label})>(
  context: context,
  builder: (_) => _ExpenseDialog(schema: schema),
);

class _ExpenseDialog extends StatefulWidget {
  final ExpenseSchema schema;
  const _ExpenseDialog({required this.schema});

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _amount = TextEditingController();
  final _label = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _label.dispose();
    super.dispose();
  }

  double? get _value {
    final v = parseAmount(_amount.text);
    return v != null && v > 0 ? v : null;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('記一筆${widget.schema.keyword}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('expense-amount'),
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: InputDecoration(
              labelText: '金額',
              suffixText: widget.schema.unit,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('expense-label'),
            controller: _label,
            decoration: const InputDecoration(
              labelText: '品項（選填）',
              border: OutlineInputBorder(),
            ),
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('expense-confirm'),
          onPressed: _value == null
              ? null
              : () => Navigator.pop(context, (
                  amount: _value!,
                  label: _label.text.trim(),
                )),
          child: const Text('加入'),
        ),
      ],
    );
  }
}
