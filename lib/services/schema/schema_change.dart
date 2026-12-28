import '../../models/vault_schema.dart';

/// 區塊屬於哪一種筆記
enum SchemaNoteKind { itinerary, placeList }

/// [schema] 裡這一種筆記的設定
NoteSchema noteSchemaOf(VaultSchema schema, SchemaNoteKind kind) =>
    switch (kind) {
      SchemaNoteKind.itinerary => schema.itinerary,
      SchemaNoteKind.placeList => schema.placeList,
    };

/// 改了 schema 之後，筆記要跟著改的一處：既有筆記裡的文字可以自動搬過去
sealed class SchemaRename {
  const SchemaRename();
}

/// 區塊（H2）改名：筆記裡的 `## 舊標題` 要改成 `## 新標題`
class SectionRenamed extends SchemaRename {
  final SchemaNoteKind note;
  final String from, to;
  const SectionRenamed({
    required this.note,
    required this.from,
    required this.to,
  });
}

/// 景點欄位改標籤：筆記裡的 `- 舊標籤：值` 要改成 `- 新標籤：值`
/// （核取方塊是 `- [x] 舊標籤`）
class FieldRenamed extends SchemaRename {
  final FieldType type;
  final String from, to;
  const FieldRenamed({
    required this.type,
    required this.from,
    required this.to,
  });
}

/// 新舊 schema 比較後，對既有筆記的影響
class SchemaImpact {
  /// 筆記可以自動跟著改的（改名）
  final List<SchemaRename> renames;

  /// 筆記會對不上、但沒辦法自動搬的（刪除、改型別、改標題行寫法）。
  /// 只做提醒：筆記的檔案本身不會被動到。
  final List<String> warnings;

  const SchemaImpact({this.renames = const [], this.warnings = const []});

  bool get isEmpty => renames.isEmpty && warnings.isEmpty;
}

String _noteName(SchemaNoteKind note) => switch (note) {
  SchemaNoteKind.itinerary => '行程筆記',
  SchemaNoteKind.placeList => '景點清單',
};

/// 比較 [before] 與 [after]，找出會讓既有筆記對不上的改動。
///
/// 只新增（新區塊、新欄位）、改順序、改 key、改行首時間格式都不會讓筆記對不上，
/// 不列出。改名要靠「同一個位置、同樣的種類」才判斷得出來：位置相同、種類相同、
/// 舊名稱在新 schema 已經不存在，才當成改名；其餘消失的名稱一律只提醒。
SchemaImpact diffSchemas(VaultSchema before, VaultSchema after) {
  final renames = <SchemaRename>[];
  final warnings = <String>[];

  void sections(SchemaNoteKind note, NoteSchema a, NoteSchema b) {
    final oldNames = {for (final s in a.sections) s.heading};
    final newNames = {for (final s in b.sections) s.heading};
    final renamedFrom = <String>{};
    for (var i = 0; i < a.sections.length && i < b.sections.length; i++) {
      final x = a.sections[i], y = b.sections[i];
      if (x.heading == y.heading) continue;
      if (x.hasItems == y.hasItems &&
          x.todos == y.todos &&
          x.stays == y.stays &&
          x.shopping == y.shopping &&
          x.transport == y.transport &&
          !newNames.contains(x.heading) &&
          !oldNames.contains(y.heading)) {
        renames.add(SectionRenamed(note: note, from: x.heading, to: y.heading));
        renamedFrom.add(x.heading);
      }
    }
    for (final s in a.sections) {
      if (newNames.contains(s.heading) || renamedFrom.contains(s.heading)) {
        continue;
      }
      warnings.add(
        '${_noteName(note)}的區塊「${s.heading}」已不在 schema 裡：'
        '筆記裡這一段不會再被當成區塊（檔案內容不變）',
      );
    }
  }

  sections(SchemaNoteKind.itinerary, before.itinerary, after.itinerary);
  sections(SchemaNoteKind.placeList, before.placeList, after.placeList);

  final oldFields = before.placeItem.fields;
  final newFields = after.placeItem.fields;
  final oldLabels = {for (final f in oldFields) f.label};
  final newLabels = {for (final f in newFields) f.label};
  final renamedLabels = <String>{};
  for (var i = 0; i < oldFields.length && i < newFields.length; i++) {
    final x = oldFields[i], y = newFields[i];
    if (x.label == y.label) continue;
    if (x.type == y.type &&
        !newLabels.contains(x.label) &&
        !oldLabels.contains(y.label)) {
      renames.add(FieldRenamed(type: x.type, from: x.label, to: y.label));
      renamedLabels.add(x.label);
    }
  }
  for (final f in oldFields) {
    if (renamedLabels.contains(f.label)) continue;
    final same = newFields.where((n) => n.label == f.label).firstOrNull;
    if (same == null) {
      warnings.add('景點欄位「${f.label}」已不在 schema 裡：筆記裡這一行不會再被當成欄位（檔案內容不變）');
    } else if (same.type != f.type) {
      warnings.add('景點欄位「${f.label}」的型別改了：筆記裡這一行的寫法可能對不上');
    }
  }

  if (before.placeItem.header != after.placeItem.header) {
    warnings.add('景點項目的標題行寫法改了：既有筆記的景點標題可能對不上');
  }
  if (before.dayItem.header != after.dayItem.header) {
    warnings.add('單日項目的標題行寫法改了：既有行程的單日標題可能對不上');
  }
  return SchemaImpact(renames: renames, warnings: warnings);
}
