import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_hotels.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/day_route.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

import 'fakes.dart';

/// 景點清單 `P.md`：甲、乙、丙有座標，缺沒有
const placesContent = '''
## 🗺️ 周邊地點

### 甲

- 經緯度：35.0000000, 139.0000000

### 乙

- 經緯度：35.0100000, 139.0100000

### 丙

- 經緯度：35.0200000, 139.0200000

### 缺

- 經緯度：
''';

final PlaceLookup fixtureLookup = buildPlaceLookup(
  notes: [
    SchemaParser(builtInSchema).parse(filePath: 'P.md', content: placesContent)
        as LocationNote,
  ],
  schema: builtInSchema,
  index: VaultLinkIndex(filePaths: ['P.md']),
);

DayRoute routeOf(
  String content, {
  List<String> headings = const [],
  DayHotels hotels = noHotels,
}) => buildDayRoute(
  body: DayBody.parse(content),
  lookup: fixtureLookup,
  headings: headings,
  hotels: hotels,
);
