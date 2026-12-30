import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/models/budget.dart' show parseAmount;
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';
import 'package:vault_trip/services/itinerary/shopping_settlement.dart'
    show plainNumber;
import 'package:vault_trip/services/onboarding/new_trip.dart';
import 'package:vault_trip/utils/date_format.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 建立旅途表單的結果；取消是 null
sealed class NewTripResult {
  const NewTripResult();
}

/// 建好了，共 [count] 個檔案
class NewTripCreated extends NewTripResult {
  final int count;
  const NewTripCreated(this.count);
}

/// 改成看示範內容
class NewTripSample extends NewTripResult {
  const NewTripSample();
}

/// 常用的貨幣（schema 的 `unit` 文字 → 顯示的名稱）；其他的自己輸入
const Map<String, String> _currencies = {
  '円': '日圓',
  '台幣': '台幣',
  '韓元': '韓元',
  '美金': '美金',
  '歐元': '歐元',
  '港幣': '港幣',
  '泰銖': '泰銖',
};
const String _other = '';

/// 選了空資料夾之後：填日期、區域、幣別，一次建好自己的旅途。
class NewTripScreen extends ConsumerStatefulWidget {
  const NewTripScreen({super.key});

  @override
  ConsumerState<NewTripScreen> createState() => _NewTripScreenState();
}

class _NewTripScreenState extends ConsumerState<NewTripScreen> {
  DateTimeRange? _dates;
  final _regions = TextEditingController();
  final _name = TextEditingController();
  final _rate = TextEditingController(text: '0.21');
  String _unit = '円';
  String _rateUnit = '台幣';
  final _unitText = TextEditingController();
  final _rateUnitText = TextEditingController();
  bool _oneFilePerDay = true;

  /// 目前這次查匯率；換了幣別或自己填了，晚回來的結果就不用
  Object? _fetching;
  String? _rateNote;

  /// 正在建立：已完成幾個
  int? _progress;
  String? _error;

  @override
  void dispose() {
    for (final c in [_regions, _name, _rate, _unitText, _rateUnitText]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _unitValue => _unit == _other ? _unitText.text.trim() : _unit;
  String get _rateUnitValue =>
      _rateUnit == _other ? _rateUnitText.text.trim() : _rateUnit;
  bool get _converts => _unitValue != _rateUnitValue;
  bool get _busy => _progress != null;

  Future<void> _pickDates() async {
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _dates,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: AppLocalizations.of(context).newTripDates,
    );
    if (picked != null) setState(() => _dates = picked);
  }

  /// 換了幣別：原本的匯率不能用。日圓換台幣有預設值，其他的查最新的
  void _currencyChanged(VoidCallback change) {
    setState(() {
      change();
      _fetching = null;
      _rateNote = null;
      _rate.text = _unitValue == '円' && _rateUnitValue == '台幣' ? '0.21' : '';
    });
    if (_rate.text.isEmpty) _fetchRate();
  }

  Future<void> _fetchRate() async {
    final from = currencyCodeOf(_unitValue);
    final to = currencyCodeOf(_rateUnitValue);
    if (from == null || to == null || from == to) return;
    final request = Object();
    setState(() {
      _fetching = request;
      _rateNote = null;
    });
    final l10n = AppLocalizations.of(context);
    String note;
    double? rate;
    try {
      final fetched = await ref.read(exchangeRateFetcherProvider)(from, to);
      rate = fetched.rate;
      note = l10n.newTripRateOf(fetched.date ?? l10n.rateLatest);
    } catch (_) {
      note = l10n.newTripRateNotFound;
    }
    if (!mounted || _fetching != request) return;
    setState(() {
      _fetching = null;
      _rateNote = note;
      if (rate != null) _rate.text = plainNumber(rate);
    });
  }

  /// 匯率：空白是先不換算；填錯時 [problem] 說明原因
  ({double? value, String? problem}) get _rateValue {
    if (!_converts || _rate.text.trim().isEmpty) {
      return (value: null, problem: null);
    }
    final v = parseAmount(_rate.text);
    return v != null && v.isFinite && v > 0
        ? (value: v, problem: null)
        : (
            value: null,
            problem: AppLocalizations.of(context).newTripNumberAboveZero,
          );
  }

  /// 還不能建立的原因；可以建立為 null
  String? _problem(List<String> regions) {
    final dates = _dates;
    if (dates == null) return AppLocalizations.of(context).newTripPickDates;
    if (tripDays(dates.start, dates.end).length > maxTripDays) {
      return AppLocalizations.of(context).newTripMaxDays(maxTripDays);
    }
    if (regions.any((r) => nameProblem(r) != null)) {
      return AppLocalizations.of(context).newTripAreaBadName;
    }
    if (_unitValue.isEmpty || _rateUnitValue.isEmpty) {
      return AppLocalizations.of(context).newTripCurrencyMissing;
    }
    if (_rateValue.problem != null) {
      return AppLocalizations.of(context).newTripRateInvalid;
    }
    if (!_oneFilePerDay) {
      if (_name.text.trim().isEmpty) {
        return AppLocalizations.of(context).newTripNameMissing;
      }
      if (nameProblem(_name.text.trim()) != null) {
        return AppLocalizations.of(context).newTripNameBadName;
      }
    }
    return null;
  }

  Future<void> _create(Map<String, String> files) async {
    final navigator = Navigator.of(context);
    setState(() {
      _progress = 0;
      _error = null;
    });
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      await createTripFiles(
        storage,
        files,
        onProgress: (done) {
          if (mounted) setState(() => _progress = done);
        },
      );
      navigator.pop<NewTripResult>(NewTripCreated(files.length));
    } catch (e) {
      recordError(e);
      if (!mounted) return;
      setState(() {
        _progress = null;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = ref.watch(builtInSchemaSourceProvider).value;
    final regions = parseRegions(_regions.text);
    final problem = _problem(regions);
    final dates = _dates;
    final files = source == null || problem != null || dates == null
        ? null
        : newTripFiles(
            source,
            NewTrip(
              start: dates.start,
              end: dates.end,
              regions: regions,
              unit: _unitValue,
              rateUnit: _rateUnitValue,
              rate: _rateValue.value,
              oneFilePerDay: _oneFilePerDay,
              name: _name.text,
            ),
          );
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).newTripCreate)),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(AppLocalizations.of(context).newTripIntro),
              const SizedBox(height: 8),
              ListTile(
                key: const Key('new-trip-dates'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.date_range),
                title: Text(AppLocalizations.of(context).newTripDate),
                subtitle: Text(
                  dates == null
                      ? AppLocalizations.of(context).newTripPickRange
                      : '${formatDate(dates.start)} – ${formatDate(dates.end)}'
                            '${AppLocalizations.of(context).newTripDayCount(tripDays(dates.start, dates.end).length)}',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: _pickDates,
              ),
              TextField(
                key: const Key('new-trip-regions'),
                controller: _regions,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).newTripAreas,
                  hintText: AppLocalizations.of(context).newTripAreasHint,
                  helperText: AppLocalizations.of(context).newTripAreasHelp,
                  errorText: regions.map(nameProblem).nonNulls.firstOrNull,
                  errorMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              ..._currency(
                'unit',
                AppLocalizations.of(context).newTripExpenseCurrency,
                _unit,
                _unitText,
                (v) => _unit = v,
              ),
              const SizedBox(height: 8),
              ..._currency(
                'rate-unit',
                AppLocalizations.of(context).newTripConvertTo,
                _rateUnit,
                _rateUnitText,
                (v) => _rateUnit = v,
              ),
              if (_converts) _rateField(),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context).newTripItineraryNotes,
                style: theme.textTheme.labelLarge,
              ),
              RadioGroup<bool>(
                groupValue: _oneFilePerDay,
                onChanged: (v) => setState(() => _oneFilePerDay = v!),
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      key: Key('new-trip-per-day'),
                      contentPadding: EdgeInsets.zero,
                      value: true,
                      title: Text(
                        AppLocalizations.of(context).newTripOnePerDay,
                      ),
                      subtitle: Text(
                        AppLocalizations.of(context).newTripOnePerDayHelp,
                      ),
                    ),
                    RadioListTile<bool>(
                      key: Key('new-trip-whole'),
                      contentPadding: EdgeInsets.zero,
                      value: false,
                      title: Text(
                        AppLocalizations.of(context).newTripOneForTrip,
                      ),
                      subtitle: Text(
                        AppLocalizations.of(context).newTripOneForTripHelp,
                      ),
                    ),
                  ],
                ),
              ),
              if (!_oneFilePerDay)
                TextField(
                  key: const Key('new-trip-name'),
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).newTripName,
                    hintText: AppLocalizations.of(context).newTripNameHint,
                    errorText: nameProblem(_name.text.trim()),
                    errorMaxLines: 2,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        files == null
                            ? AppLocalizations.of(context).newTripWillCreate
                            : AppLocalizations.of(
                                context,
                              ).newTripWillCreateFiles(files.length),
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        files == null
                            ? (problem ??
                                  AppLocalizations.of(context).newTripLoading)
                            : _summary(files.keys),
                        key: const Key('new-trip-preview'),
                      ),
                    ],
                  ),
                ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    AppLocalizations.of(context).newTripRetryNote(error),
                    key: const Key('new-trip-error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                TextButton(
                  key: const Key('new-trip-sample'),
                  onPressed: _busy
                      ? null
                      : () => Navigator.pop<NewTripResult>(
                          context,
                          const NewTripSample(),
                        ),
                  child: Text(AppLocalizations.of(context).newTripSeeSample),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('new-trip-create'),
                    onPressed: files == null || _busy
                        ? null
                        : () => _create(files),
                    child: Text(
                      _busy
                          ? AppLocalizations.of(context).newTripCreating(
                              _progress!,
                              '${files?.length ?? ''}',
                            )
                          : (_error == null
                                ? AppLocalizations.of(context).commonCreate
                                : AppLocalizations.of(context).newTripRetry),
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

  /// 同一個資料夾的檔案寫成一行；很多個時只寫頭尾
  String _summary(Iterable<String> paths) {
    final groups = <String, List<String>>{};
    for (final path in paths) {
      final slash = path.lastIndexOf('/') + 1;
      groups
          .putIfAbsent(path.substring(0, slash), () => [])
          .add(path.substring(slash));
    }
    String names(List<String> n) => n.length <= 3
        ? n.join(activeL10n.listSeparator)
        : activeL10n.newTripFileNames(n.first, n.last, n.length);
    return [
      for (final MapEntry(key: folder, :value) in groups.entries)
        '$folder${folder.isEmpty ? '' : '　'}${names(value)}',
    ].join('\n');
  }

  Widget _rateField() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: TextField(
          key: const Key('new-trip-rate'),
          controller: _rate,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: AppLocalizations.of(
              context,
            ).newTripRateLabel(_unitValue, _rateUnitValue),
            errorText: _rateValue.problem,
            helperText: _rateNote,
            helperMaxLines: 2,
          ),
          onChanged: (_) => setState(() {
            _fetching = null;
            _rateNote = null;
          }),
        ),
      ),
      if (currencyCodeOf(_unitValue) != null &&
          currencyCodeOf(_rateUnitValue) != null)
        TextButton(
          key: const Key('new-trip-rate-fetch'),
          onPressed: _fetching != null ? null : _fetchRate,
          child: Text(
            _fetching != null
                ? AppLocalizations.of(context).newTripUpdating
                : AppLocalizations.of(context).newTripFetchLatest,
          ),
        ),
    ],
  );

  List<Widget> _currency(
    String key,
    String label,
    String value,
    TextEditingController custom,
    ValueChanged<String> assign,
  ) => [
    Row(
      children: [
        Expanded(child: Text(label)),
        DropdownButton<String>(
          key: Key('new-trip-$key'),
          value: value,
          items: [
            for (final MapEntry(key: unit, value: name) in _currencies.entries)
              DropdownMenuItem(value: unit, child: Text(name)),
            DropdownMenuItem(
              value: _other,
              child: Text(AppLocalizations.of(context).newTripOther),
            ),
          ],
          onChanged: (v) => _currencyChanged(() => assign(v!)),
        ),
      ],
    ),
    if (value == _other)
      TextField(
        key: Key('new-trip-$key-text'),
        controller: custom,
        decoration: InputDecoration(
          labelText: AppLocalizations.of(context).newTripCurrencyHint,
        ),
        // 打字中途不查匯率，按完成或「抓最新」才查
        onChanged: (_) => setState(() {
          _fetching = null;
          _rateNote = null;
          _rate.clear();
        }),
        onSubmitted: (_) => _currencyChanged(() {}),
      ),
  ];
}
