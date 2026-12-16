import 'day_body.dart';
import 'reminder_zones.dart';

/// 住宿區塊裡的一筆住宿。寫法：最上層一行是名稱，底下縮排的 `欄位：值` 是細節。
///
/// ```
/// - 示範飯店
///   - 入住：2027-03-12 15:00
///   - 退房：2027-03-15 11:00
///   - 地址：東京都台東區 1-2-3
///   - 訂房代碼：ABC123
///   - 取消期限：2027-03-10 23:59 JST
/// ```
///
/// 日期一律寫完整的 `YYYY-MM-DD`（可接 `HH:mm` 與時區簡稱）。不認得的子項目放進 [notes]。
class Stay {
  final String name;

  /// 入住、退房的日期與時間。時間沒寫時，牆上時間為 00:00，用 [checkInHasTime] 判斷。
  final DateTime? checkIn;
  final bool checkInHasTime;
  final DateTime? checkOut;
  final bool checkOutHasTime;
  final String? address;
  final String? confirmation;

  /// 取消期限（含時間；沒寫時間為 null，視為當天結束）
  final DateTime? cancelBy;
  final bool cancelByHasTime;

  /// 取消期限的時區（IANA 代碼）；沒標就跟手機
  final String? cancelZone;

  /// 不認得的子項目文字
  final List<String> notes;

  const Stay({
    required this.name,
    this.checkIn,
    this.checkInHasTime = false,
    this.checkOut,
    this.checkOutHasTime = false,
    this.address,
    this.confirmation,
    this.cancelBy,
    this.cancelByHasTime = false,
    this.cancelZone,
    this.notes = const [],
  });

  /// [date] 這一晚（日期當天入住、隔天早上離開）是不是住在這裡：入住日 ≤ date < 退房日。
  /// 沒有退房日就只算入住那一晚。沒有入住日的算不出來，回傳 false。
  bool coversNight(DateTime date) {
    final inDate = checkIn;
    if (inDate == null) return false;
    final day = DateTime(date.year, date.month, date.day);
    final start = DateTime(inDate.year, inDate.month, inDate.day);
    if (day.isBefore(start)) return false;
    final out = checkOut;
    if (out == null) return day == start;
    return day.isBefore(DateTime(out.year, out.month, out.day));
  }

  /// 取消期限前的提醒時間：期限前 24 小時；期限沒寫時間就是前一天 09:00。
  /// 沒有取消期限為 null。
  DateTime? get cancelReminder {
    final by = cancelBy;
    if (by == null) return null;
    return cancelByHasTime
        ? by.subtract(const Duration(days: 1))
        : DateTime(by.year, by.month, by.day - 1, 9);
  }
}

final RegExp _dateTime = RegExp(
  r'^(\d{4})-(\d{1,2})-(\d{1,2})'
  r'(?:[ \t]+(\d{1,2})[:：](\d{2}))?'
  '(?:[ \\t]*(${reminderZonePattern()})(?![A-Za-z]))?',
);

typedef _Parsed = ({DateTime at, bool hasTime, String? zone});

_Parsed? _parseDateTime(String value) {
  final m = _dateTime.firstMatch(value.trim());
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final date = DateTime(y, mo, d);
  if (date.year != y || date.month != mo || date.day != d) return null;
  final hasTime = m.group(4) != null;
  final h = hasTime ? int.parse(m.group(4)!) : 0;
  final min = hasTime ? int.parse(m.group(5)!) : 0;
  if (h > 23 || min > 59) return null;
  final zone = m.group(6);
  return (
    at: DateTime(y, mo, d, h, min),
    hasTime: hasTime,
    zone: zone == null ? null : reminderZoneIdOf(zone),
  );
}

const _checkInKeys = ['入住', '入住時間', 'check-in', 'checkin', 'check in'];
const _checkOutKeys = ['退房', '退房時間', 'check-out', 'checkout', 'check out'];
const _addressKeys = ['地址', 'address'];

/// 訂房代碼等「分享前要留意」的欄位名稱（小寫）
const confirmationKeys = ['訂房代碼', '預約代碼', '訂單編號', '確認碼', 'confirmation'];
const _cancelKeys = ['取消期限', '免費取消', 'cancel by', 'cancellation'];

final RegExp _field = RegExp(r'^([^:：]+)[:：]\s*(.*)$');
final RegExp _wikilink = RegExp(r'\[\[([^\[\]|]*)(?:\|([^\[\]]*))?\]\]');

String _cleanName(String text) => text.replaceAllMapped(_wikilink, (m) {
  final alias = m.group(2);
  if (alias != null && alias.isNotEmpty) return alias;
  final target = m.group(1)!;
  return target.contains('#') ? target.split('#').last : target;
}).trim();

/// 住宿區塊 [body]（標題之後的文字）裡的住宿，依原文順序。
List<Stay> staysOfSection(String body) {
  final day = DayBody.parse(body);
  final stays = <Stay>[];
  for (var i = 0; i < day.blocks.length; i++) {
    final block = day.blocks[i];
    if (!block.isItem || day.depthOf(i) != 0) continue;
    final end = day.unitEnd(i);
    _Parsed? checkIn, checkOut, cancel;
    String? address, confirmation;
    final notes = <String>[];
    for (var j = i + 1; j < end; j++) {
      final text = day.blocks[j].text.trim();
      final m = _field.firstMatch(text);
      final key = m?.group(1)!.trim().toLowerCase();
      final value = m?.group(2)!.trim() ?? '';
      if (m != null && _checkInKeys.contains(key)) {
        checkIn = _parseDateTime(value) ?? checkIn;
      } else if (m != null && _checkOutKeys.contains(key)) {
        checkOut = _parseDateTime(value) ?? checkOut;
      } else if (m != null && _cancelKeys.contains(key)) {
        cancel = _parseDateTime(value) ?? cancel;
      } else if (m != null && _addressKeys.contains(key) && value.isNotEmpty) {
        address = value;
      } else if (m != null &&
          confirmationKeys.contains(key) &&
          value.isNotEmpty) {
        confirmation = value;
      } else if (text.isNotEmpty) {
        notes.add(text);
      }
    }
    final name = _cleanName(block.text);
    if (name.isEmpty) continue;
    stays.add(
      Stay(
        name: name,
        checkIn: checkIn?.at,
        checkInHasTime: checkIn?.hasTime ?? false,
        checkOut: checkOut?.at,
        checkOutHasTime: checkOut?.hasTime ?? false,
        address: address,
        confirmation: confirmation,
        cancelBy: cancel?.at,
        cancelByHasTime: cancel?.hasTime ?? false,
        cancelZone: cancel?.zone,
        notes: notes,
      ),
    );
  }
  return stays;
}
