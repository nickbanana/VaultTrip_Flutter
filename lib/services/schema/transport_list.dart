import '../../utils/date_format.dart';
import 'day_body.dart';
import 'reminder_zones.dart';
import 'shopping_list.dart';
import 'stay_list.dart' show confirmationKeys, hasLink;

/// 交通的出發或抵達：當地時間加地點。
class TransportPoint {
  /// 日期與時間（當地時間）。時間沒寫時，牆上時間為 00:00，用 [hasTime] 判斷。
  final DateTime at;
  final bool hasTime;

  /// 標明的時區（IANA 代碼）；沒標就是沒說，不換算
  final String? zone;

  /// 日期時間後面寫的地點（機場、車站、碼頭…）；沒寫為 null
  final String? place;

  const TransportPoint({
    required this.at,
    this.hasTime = false,
    this.zone,
    this.place,
  });

  DateTime get day => DateTime(at.year, at.month, at.day);

  @override
  bool operator ==(Object other) =>
      other is TransportPoint &&
      other.at == at &&
      other.hasTime == hasTime &&
      other.zone == zone &&
      other.place == place;

  @override
  int get hashCode => Object.hash(at, hasTime, zone, place);
}

/// 交通安排區塊裡一筆有訂位的交通。寫法：最上層一行是名稱（自己寫，不分交通工具），
/// 底下縮排的 `欄位：值` 是細節，欄位都選填。
///
/// ```
/// - 長榮 BR198 桃園 → 成田
///   - 出發：2027-03-12 08:30 桃園機場 T2
///   - 抵達：2027-03-12 12:50 成田機場 T1
///   - 訂位代號：ABC123
///   - 座位：32A
///   - 行李：托運 23 公斤
/// ```
///
/// 出發與抵達各用當地時間，所以時間軸上的長度不是實際花的時間。
/// 抵達只寫時間（`抵達：12:50 成田機場`）就是和出發同一天。
class Transport {
  /// 名稱，連結已換成顯示的文字
  final String name;

  /// 名稱原文裡有連結才有，畫面用它做成可以點的連結
  final String? linkedName;
  final TransportPoint? departure;
  final TransportPoint? arrival;
  final String? confirmation;
  final String? seat;
  final String? luggage;

  /// 不認得的子項目文字
  final List<String> notes;

  const Transport({
    required this.name,
    this.linkedName,
    this.departure,
    this.arrival,
    this.confirmation,
    this.seat,
    this.luggage,
    this.notes = const [],
  });

  /// 有出發或抵達的日期才算有訂位的交通；其餘是一般的自由文字
  bool get isBooked => departure != null || arrival != null;

  /// 第一天（出發日；沒寫出發就是抵達日）
  DateTime? get firstDay => (departure ?? arrival)?.day;

  /// 最後一天（抵達日；沒寫抵達就是出發日）
  DateTime? get lastDay => (arrival ?? departure)?.day;

  /// [date] 這一天有沒有搭乘：出發日 ≤ date ≤ 抵達日（過夜的班次兩天都算）
  bool coversDate(DateTime date) {
    final first = firstDay;
    final last = lastDay;
    if (first == null || last == null) return false;
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(first) && !day.isAfter(last);
  }
}

const _departureKeys = ['出發', '出發時間', 'departure', 'depart'];
const _arrivalKeys = ['抵達', '抵達時間', '到達', 'arrival', 'arrive'];
const _seatKeys = ['座位', '座位號碼', 'seat'];
const _luggageKeys = ['行李', 'luggage', 'baggage'];

final RegExp _field = RegExp(r'^([^:：]+)[:：]\s*(.*)$');

final RegExp _pointValue = RegExp(
  r'^(?:(\d{4})-(\d{1,2})-(\d{1,2})(?:[ \t]+|$))?'
  r'(?:(\d{1,2})[:：](\d{2}))?'
  '(?:[ \\t]*(${reminderZonePattern()})(?![A-Za-z]))?'
  r'(?:[ \t]+(.*))?$',
);

/// `2027-03-12 08:30 桃園機場` → 點。日期要寫完整；[sameDay] 不是 null 時，
/// 可以只寫時間（`12:50 成田機場`）當作那一天。看不懂回傳 null。
TransportPoint? parseTransportPoint(String value, {DateTime? sameDay}) {
  final m = _pointValue.firstMatch(value.trim());
  if (m == null) return null;
  DateTime? date;
  if (m.group(1) != null) {
    date = validDate(m.group(1)!, m.group(2)!, m.group(3)!);
  } else if (m.group(4) != null) {
    date = sameDay;
  }
  if (date == null) return null;
  final hasTime = m.group(4) != null;
  final h = hasTime ? int.parse(m.group(4)!) : 0;
  final min = hasTime ? int.parse(m.group(5)!) : 0;
  if (h > 23 || min > 59) return null;
  final zone = m.group(6);
  final place = m.group(7)?.trim();
  return TransportPoint(
    at: DateTime(date.year, date.month, date.day, h, min),
    hasTime: hasTime,
    zone: zone == null ? null : reminderZoneIdOf(zone),
    place: place == null || place.isEmpty ? null : place,
  );
}

/// 交通安排區塊 [body]（標題之後的文字）裡的交通，依原文順序。
/// 沒有出發或抵達日期的項目也會回傳（[Transport.isBooked] 是 false），由呼叫的人決定要不要用。
List<Transport> transportsOfSection(String body) {
  final day = DayBody.parse(body);
  final result = <Transport>[];
  for (var i = 0; i < day.blocks.length; i++) {
    final block = day.blocks[i];
    if (!block.isItem || day.depthOf(i) != 0) continue;
    final end = day.unitEnd(i);
    String? departureText, arrivalText, confirmation, seat, luggage;
    final notes = <String>[];
    for (var j = i + 1; j < end; j++) {
      final text = day.blocks[j].text.trim();
      final m = _field.firstMatch(text);
      final key = m?.group(1)!.trim().toLowerCase();
      final value = m?.group(2)!.trim() ?? '';
      if (m != null && _departureKeys.contains(key)) {
        departureText = value;
      } else if (m != null && _arrivalKeys.contains(key)) {
        arrivalText = value;
      } else if (m != null &&
          confirmationKeys.contains(key) &&
          value.isNotEmpty) {
        confirmation = value;
      } else if (m != null && _seatKeys.contains(key) && value.isNotEmpty) {
        seat = value;
      } else if (m != null && _luggageKeys.contains(key) && value.isNotEmpty) {
        luggage = value;
      } else if (text.isNotEmpty) {
        notes.add(text);
      }
    }
    final name = cleanLinks(block.text);
    if (name.isEmpty) continue;
    final departure = departureText == null
        ? null
        : parseTransportPoint(departureText);
    final arrival = arrivalText == null
        ? null
        : parseTransportPoint(arrivalText, sameDay: departure?.day);
    result.add(
      Transport(
        name: name,
        linkedName: hasLink(block.text) ? block.text.trim() : null,
        departure: departure,
        arrival: arrival,
        confirmation: confirmation,
        seat: seat,
        luggage: luggage,
        notes: notes,
      ),
    );
  }
  return result;
}

/// 畫面上的時間文字：`08:30 JST`；日期和 [viewing]（正在看的那天）不同才加 `3/13`；
/// 只寫日期沒寫時間就只顯示日期。地點另外顯示，不在這裡。
String transportTimeText(TransportPoint p, {DateTime? viewing}) {
  String two(int n) => n.toString().padLeft(2, '0');
  final sameDay =
      viewing != null &&
      p.day == DateTime(viewing.year, viewing.month, viewing.day);
  final parts = [
    if (!sameDay || !p.hasTime) '${p.at.month}/${p.at.day}',
    if (p.hasTime) '${two(p.at.hour)}:${two(p.at.minute)}',
    ?reminderZoneLabel(p.zone),
  ];
  return parts.join(' ');
}
