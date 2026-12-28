import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 單日頁上顯示行程筆記的其他區塊（航班、交通、住宿、備註等）。
/// 區塊裡有項目寫到這一天（例如 `3/12：成田機場 → 淺草`）時，只顯示那幾項、預設展開；
/// 其餘區塊收在「其他資訊」裡，點開看全文。沒有任何內容就不佔空間。
class DaySectionsBox extends StatelessWidget {
  final List<DaySection> sections;
  final String sourcePath;

  const DaySectionsBox({
    super.key,
    required this.sections,
    required this.sourcePath,
  });

  @override
  Widget build(BuildContext context) {
    if (sections.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final today = [
      for (final s in sections)
        if (s.matched != null) s,
    ];
    final rest = [
      for (final s in sections)
        if (s.matched == null) s,
    ];
    return Column(
      key: const Key('day-sections-box'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, s) in today.indexed)
          Container(
            key: Key('day-section-today-$i'),
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.heading,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                VaultMarkdownBlock(data: s.matched!, sourcePath: sourcePath),
              ],
            ),
          ),
        if (rest.isNotEmpty)
          Card(
            key: const Key('day-sections-other'),
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              // 預設是置中，內容短的時候會浮在中間
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              title: Text(AppLocalizations.of(context).dayOtherInfo),
              subtitle: Text(rest.map((s) => s.heading).join('、')),
              children: [
                for (final (i, s) in rest.indexed)
                  Padding(
                    key: Key('day-section-other-$i'),
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.heading, style: theme.textTheme.titleSmall),
                        VaultMarkdownBlock(
                          data: s.text,
                          sourcePath: sourcePath,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
