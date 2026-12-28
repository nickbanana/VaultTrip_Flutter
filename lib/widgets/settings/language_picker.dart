import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/providers/locale_provider.dart';

/// 設定頁的介面語言選擇（跟隨系統／繁體中文／English）
class LanguagePicker extends ConsumerWidget {
  const LanguagePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(languageProvider);
    String label(AppLanguage l) => switch (l) {
      AppLanguage.system => l10n.languageSystem,
      AppLanguage.zh => l10n.languageZh,
      AppLanguage.en => l10n.languageEn,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final language in AppLanguage.values)
              ChoiceChip(
                key: Key('language-${language.storageValue}'),
                label: Text(label(language)),
                selected: selected == language,
                onSelected: (_) =>
                    ref.read(languageProvider.notifier).select(language),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(l10n.languageHelp, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
