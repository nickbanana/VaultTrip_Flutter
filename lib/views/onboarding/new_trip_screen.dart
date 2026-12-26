import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/budget.dart' show parseAmount;
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';
import 'package:vault_trip/services/itinerary/shopping_settlement.dart'
    show plainNumber;
import 'package:vault_trip/services/onboarding/new_trip.dart';
import 'package:vault_trip/utils/date_format.dart';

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
      helpText: '出發日與回程日',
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
    String note;
    double? rate;
    try {
      final fetched = await ref.read(exchangeRateFetcherProvider)(from, to);
      rate = fetched.rate;
      note = '${fetched.date ?? '最新'} 的匯率';
    } catch (_) {
      note = '查不到匯率。可以自己填，或先留空，之後在設定裡再填';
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
        : (value: null, problem: '請輸入大於 0 的數字');
  }

  /// 還不能建立的原因；可以建立為 null
  String? _problem(List<String> regions) {
    final dates = _dates;
    if (dates == null) return '先選日期';
    if (tripDays(dates.start, dates.end).length > maxTripDays) {
      return '最多 $maxTripDays 天';
    }
    if (regions.any((r) => nameProblem(r) != null)) return '區域的名稱不能當檔名';
    if (_unitValue.isEmpty || _rateUnitValue.isEmpty) return '幣別還沒填';
    if (_rateValue.problem != null) return '匯率不是有效的數字';
    if (!_oneFilePerDay) {
      if (_name.text.trim().isEmpty) return '旅途名稱還沒填';
      if (nameProblem(_name.text.trim()) != null) return '旅途名稱不能當檔名';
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
        appBar: AppBar(title: const Text('建立旅途')),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('這是空的資料夾。填好之後會幫你建立筆記，也可以在 Obsidian 裡改。'),
              const SizedBox(height: 8),
              ListTile(
                key: const Key('new-trip-dates'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.date_range),
                title: const Text('日期'),
                subtitle: Text(
                  dates == null
                      ? '選出發日與回程日'
                      : '${formatDate(dates.start)} – ${formatDate(dates.end)}'
                            '（${tripDays(dates.start, dates.end).length} 天）',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: _pickDates,
              ),
              TextField(
                key: const Key('new-trip-regions'),
                controller: _regions,
                decoration: InputDecoration(
                  labelText: '要去的區域（可不填）',
                  hintText: '東京、箱根',
                  helperText: '一區一份景點清單，之後也可以再加',
                  errorText: regions.map(nameProblem).nonNulls.firstOrNull,
                  errorMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              ..._currency('unit', '花費的幣別', _unit, _unitText, (v) => _unit = v),
              const SizedBox(height: 8),
              ..._currency(
                'rate-unit',
                '換算成（和花費相同就不換算）',
                _rateUnit,
                _rateUnitText,
                (v) => _rateUnit = v,
              ),
              if (_converts) _rateField(),
              const SizedBox(height: 16),
              Text('行程筆記', style: theme.textTheme.labelLarge),
              RadioGroup<bool>(
                groupValue: _oneFilePerDay,
                onChanged: (v) => setState(() => _oneFilePerDay = v!),
                child: const Column(
                  children: [
                    RadioListTile<bool>(
                      key: Key('new-trip-per-day'),
                      contentPadding: EdgeInsets.zero,
                      value: true,
                      title: Text('一天一份'),
                      subtitle: Text('手機和電腦改不同天，不會互相衝突'),
                    ),
                    RadioListTile<bool>(
                      key: Key('new-trip-whole'),
                      contentPadding: EdgeInsets.zero,
                      value: false,
                      title: Text('整趟一份'),
                      subtitle: Text('在 Obsidian 可以一次看完'),
                    ),
                  ],
                ),
              ),
              if (!_oneFilePerDay)
                TextField(
                  key: const Key('new-trip-name'),
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: '旅途名稱（當檔名）',
                    hintText: '東京冬遊',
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
                        files == null ? '會建立' : '會建立 ${files.length} 個檔案',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        files == null
                            ? (problem ?? '載入中…')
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
                    '$error\n再試一次會從沒建立的繼續，已經有的不會覆蓋。',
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
                  child: const Text('看看範例'),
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
                          ? '建立中 $_progress／${files?.length ?? ''}'
                          : (_error == null ? '建立' : '再試一次'),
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
    String names(List<String> n) =>
        n.length <= 3 ? n.join('、') : '${n.first} … ${n.last}（${n.length} 份）';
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
            labelText: '1 $_unitValue = 幾 $_rateUnitValue（空白先不換算）',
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
          child: Text(_fetching != null ? '更新中…' : '抓最新'),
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
            const DropdownMenuItem(value: _other, child: Text('其他')),
          ],
          onChanged: (v) => _currencyChanged(() => assign(v!)),
        ),
      ],
    ),
    if (value == _other)
      TextField(
        key: Key('new-trip-$key-text'),
        controller: custom,
        decoration: const InputDecoration(labelText: '幣別（例如 英鎊，或代碼 GBP）'),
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
