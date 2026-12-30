import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settlement_fees_provider.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/shopping_settlement.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/views/itinerary/shopping_actions.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 和一位委託人結算：選已買的項目，換算、加手續費，整理成文字分享
class ShoppingSettlementScreen extends ConsumerWidget {
  final String client;
  const ShoppingSettlementScreen({super.key, required this.client});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    // 上次的手續費讀好才建表單，輸入框才有正確的初始值
    final fees = ref.watch(settlementFeesProvider).value;
    return schema == null || fees == null
        ? Scaffold(
            appBar: AppBar(
              title: Text(AppLocalizations.of(context).settleTitle(client)),
            ),
            body: const Center(child: CircularProgressIndicator()),
          )
        : _Settlement(client: client, schema: schema, initialFees: fees);
  }
}

/// 項目的身分：檔案、項目行原文、同樣的行裡第幾個。
/// 補上實付後行號會變，勾選還是跟著同一項
typedef _ItemId = (String path, String line, int nth);

class _Settlement extends ConsumerStatefulWidget {
  final String client;
  final VaultSchema schema;
  final SettlementFees initialFees;
  const _Settlement({
    required this.client,
    required this.schema,
    required this.initialFees,
  });

  @override
  ConsumerState<_Settlement> createState() => _SettlementState();
}

class _SettlementState extends ConsumerState<_Settlement> {
  /// 使用者改過的勾選；沒改過的用預設（有實付、未收款）
  final Map<_ItemId, bool> _picked = {};
  late final TextEditingController _rate = TextEditingController(
    text: switch (_expenses.rate) {
      null => '',
      final rate => plainNumber(rate),
    },
  );
  late final TextEditingController _percent = TextEditingController(
    text: _feeText(widget.initialFees.percent),
  );
  late final TextEditingController _fixed = TextEditingController(
    text: _feeText(widget.initialFees.fixed),
  );
  late bool _itemized = widget.initialFees.itemized;
  bool _fetching = false;
  bool _saving = false;
  String? _rateNote;

  ExpenseSchema get _expenses => widget.schema.dayItem.expenses;

  static String _feeText(double v) => v == 0 ? '' : plainNumber(v);

  @override
  void dispose() {
    _rate.dispose();
    _percent.dispose();
    _fixed.dispose();
    super.dispose();
  }

  /// 空白是 0；不是數字或負數為 null
  static double? _amount(TextEditingController c) {
    if (c.text.trim().isEmpty) return 0;
    final v = parseAmount(c.text);
    return v != null && v.isFinite && v >= 0 ? v : null;
  }

  /// 匯率可以留空（不換算），但不能是 0
  bool get _rateValid {
    final v = _amount(_rate);
    return v != null && (v > 0 || _rate.text.trim().isEmpty);
  }

  SettlementFees? get _fees {
    final percent = _amount(_percent), fixed = _amount(_fixed);
    return percent == null || fixed == null
        ? null
        : SettlementFees(percent: percent, fixed: fixed, itemized: _itemized);
  }

  void _feesChanged() {
    setState(() {});
    final fees = _fees;
    if (fees != null) ref.read(settlementFeesProvider.notifier).save(fees);
  }

  Future<void> _fetchRate(String from, String to) async {
    setState(() {
      _fetching = true;
      _rateNote = null;
    });
    String note;
    try {
      final fetched = await ref.read(exchangeRateFetcherProvider)(from, to);
      if (!mounted) return;
      _rate.text = plainNumber(fetched.rate);
      note = activeL10n.settleRateFetched(
        fetched.date ?? activeL10n.rateLatest,
      );
    } on ExchangeRateException catch (e) {
      note = e.message;
    } catch (_) {
      note = AppLocalizations.of(context).settleRateUpdateFailed;
    }
    if (!mounted) return;
    setState(() {
      _fetching = false;
      _rateNote = note;
    });
  }

  Future<void> _markReceived(List<NoteShopping> items) async {
    final ok = await confirmDialog(
      context,
      title: AppLocalizations.of(context).settleMarkTitle,
      message: AppLocalizations.of(context).settleMarkBody(items.length),
      confirmLabel: AppLocalizations.of(context).settleMark,
      confirmKey: const Key('settle-received-confirm'),
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    final saved = await ShoppingActions(
      ref: ref,
      schema: widget.schema,
    ).markReceived(messenger, items);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!saved) return;
    messenger.showMessage(AppLocalizations.of(context).settleMarked);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(parsedNotesProvider).value?.notes ?? const [];
    final all = collectShopping(notes, widget.schema);
    final mine = [
      for (final s in all)
        if (s.item.hasCheckbox && s.item.client == widget.client) s,
    ];
    final bought = [
      for (final s in mine)
        if (s.item.done) s,
    ];
    final notBought = mine.length - bought.length;

    final seen = <(String, String), int>{};
    final ids = <_ItemId>[];
    for (final s in bought) {
      final key = (s.note.filePath, s.item.line);
      final nth = seen.update(key, (n) => n + 1, ifAbsent: () => 0);
      ids.add((key.$1, key.$2, nth));
    }
    bool isPicked(int i) {
      final item = bought[i].item;
      return item.paidTotal != null && (_picked[ids[i]] ?? !item.received);
    }

    final chosen = [
      for (var i = 0; i < bought.length; i++)
        if (isPicked(i)) bought[i],
    ];
    final fees = _fees;
    final text = chosen.isEmpty || fees == null || !_rateValid
        ? null
        : settlementText(
            ShoppingSettlement(
              client: widget.client,
              items: [for (final s in chosen) s.item],
              rate: _rate.text.trim().isEmpty ? null : _amount(_rate),
              unit: _expenses.unit,
              rateUnit: _expenses.rateUnit,
              fees: fees,
            ),
          );
    final from = currencyCodeOf(_expenses.unit);
    final to = currencyCodeOf(_expenses.rateUnit);
    final feeUnit = _rate.text.trim().isEmpty
        ? _expenses.unit
        : _expenses.rateUnit;
    final theme = Theme.of(context);

    InputDecoration field(String label, bool valid, String error) =>
        InputDecoration(labelText: label, errorText: valid ? null : error);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).settleTitle(widget.client)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (bought.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(AppLocalizations.of(context).settleNoBought),
            ),
          for (final (i, s) in bought.indexed)
            _itemTile(i, s, isPicked(i), (v) {
              setState(() => _picked[ids[i]] = v);
            }, () => _edit(s, notes, all)),
          if (notBought > 0)
            Text(
              AppLocalizations.of(context).settleNotBought(notBought),
              key: const Key('settle-not-bought'),
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('settle-rate'),
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: field(
                    AppLocalizations.of(
                      context,
                    ).settleRateLabel(_expenses.unit, _expenses.rateUnit),
                    _rateValid,
                    AppLocalizations.of(context).newTripNumberAboveZero,
                  ),
                  onChanged: (_) => setState(() => _rateNote = null),
                ),
              ),
              if (from != null && to != null && from != to)
                TextButton(
                  key: const Key('settle-rate-fetch'),
                  onPressed: _fetching ? null : () => _fetchRate(from, to),
                  child: Text(
                    _fetching
                        ? AppLocalizations.of(context).newTripUpdating
                        : AppLocalizations.of(context).newTripFetchLatest,
                  ),
                ),
            ],
          ),
          if (_rateNote != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_rateNote!, style: theme.textTheme.bodySmall),
            ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (key, label, controller) in [
                ('percent', AppLocalizations.of(context).settleFee, _percent),
                (
                  'fixed',
                  AppLocalizations.of(context).settleFixedFee(feeUnit),
                  _fixed,
                ),
              ]) ...[
                if (key == 'fixed') const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: Key('settle-$key'),
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: field(
                      label,
                      _amount(controller) != null,
                      AppLocalizations.of(context).settleEnterNumber,
                    ),
                    onChanged: (_) => _feesChanged(),
                  ),
                ),
              ],
            ],
          ),
          SwitchListTile(
            key: const Key('settle-itemized'),
            contentPadding: EdgeInsets.zero,
            title: Text(AppLocalizations.of(context).settleShowRates),
            subtitle: Text(AppLocalizations.of(context).settleShowRatesHelp),
            value: _itemized,
            onChanged: (v) {
              _itemized = v;
              _feesChanged();
            },
          ),
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context).settleShareContent,
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 4),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                text ??
                    (chosen.isEmpty
                        ? AppLocalizations.of(context).settleNoneSelected
                        : AppLocalizations.of(context).settleInvalidNumbers),
                key: const Key('settle-text'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('settle-received'),
            icon: const Icon(Icons.paid_outlined),
            label: Text(AppLocalizations.of(context).settleReceivedMark),
            onPressed: chosen.isEmpty || _saving
                ? null
                : () => _markReceived(chosen),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('settle-copy'),
                  icon: const Icon(Icons.copy),
                  label: Text(AppLocalizations.of(context).commonCopy),
                  onPressed: text == null
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final l10n = AppLocalizations.of(context);
                          await Clipboard.setData(ClipboardData(text: text));
                          messenger.showMessage(l10n.commonCopied);
                        },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('settle-share'),
                  icon: const Icon(Icons.share),
                  label: Text(AppLocalizations.of(context).viewerShare),
                  onPressed: text == null
                      ? null
                      : () => ref
                            .read(noteSharerProvider)
                            .shareText(
                              text,
                              title: AppLocalizations.of(
                                context,
                              ).settleShareTitle(widget.client),
                            ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _edit(
    NoteShopping s,
    List<ParsedNote> notes,
    List<NoteShopping> all,
  ) {
    final roster = clientRosterOf(notes);
    return ShoppingActions(ref: ref, schema: widget.schema).edit(
      context,
      s.note.filePath,
      s.item,
      clientChoices(roster, [for (final s in all) s.item]),
      roster,
    );
  }

  Widget _itemTile(
    int i,
    NoteShopping s,
    bool picked,
    ValueChanged<bool> onPicked,
    VoidCallback onEdit,
  ) {
    final item = s.item;
    final name =
        '${item.name}${item.quantity == 1 ? '' : ' ×${item.quantity}'}';
    final total = item.paidTotal;
    if (total == null) {
      return ListTile(
        key: Key('settle-item-$i'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          Icons.warning_amber_rounded,
          color: Theme.of(context).colorScheme.error,
        ),
        title: Text(name),
        subtitle: Text(AppLocalizations.of(context).settleNoActual),
        onTap: onEdit,
      );
    }
    return CheckboxListTile(
      key: Key('settle-item-$i'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(name),
      subtitle: item.received
          ? Text(AppLocalizations.of(context).settleReceived)
          : null,
      secondary: Text('${formatAmount(total)} ${_expenses.unit}'),
      value: picked,
      onChanged: _saving ? null : (v) => onPicked(v!),
    );
  }
}
