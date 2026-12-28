import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 記一筆花費的對話框：金額（必填）、品項與分類（選填）。取消回傳 null。
Future<({double amount, String label, String? category})?> showExpenseDialog(
  BuildContext context,
  ExpenseSchema schema,
) => showDialog<({double amount, String label, String? category})>(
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
  String? _category;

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
      title: Text(
        AppLocalizations.of(context).expenseAddKeyword(widget.schema.keyword),
      ),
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
              labelText: AppLocalizations.of(context).expenseAmount,
              suffixText: widget.schema.unit,
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('expense-label'),
            controller: _label,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).expenseItemOptional,
              border: OutlineInputBorder(),
            ),
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
            ],
          ),
          if (widget.schema.categories.isNotEmpty) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  for (final c in widget.schema.categories)
                    ChoiceChip(
                      key: Key('expense-category-$c'),
                      label: Text(c),
                      selected: _category == c,
                      // 再點一次取消選取（分類是選填）
                      onSelected: (on) =>
                          setState(() => _category = on ? c : null),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context).commonCancel),
        ),
        TextButton(
          key: const Key('expense-confirm'),
          onPressed: _value == null
              ? null
              : () => Navigator.pop(context, (
                  amount: _value!,
                  label: _label.text.trim(),
                  category: _category,
                )),
          child: Text(AppLocalizations.of(context).commonAdd),
        ),
      ],
    );
  }
}
