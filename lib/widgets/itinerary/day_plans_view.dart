import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/day_plan_selection_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 採用或取消採用某個方案時的回呼：方案標頭的 block index、當時的原文行，與要不要採用
typedef AdoptPlanCallback =
    Future<void> Function(int index, List<String> lines, bool adopt);

/// 有兩個以上方案的一天（`Plan A`／`Plan B`）：上方切換方案、顯示條件，
/// 下方是共用項目與選到的方案內容（清單，不畫時間軸），可以用核取方塊採用方案。
/// 選到哪個方案是暫時的，每天各自記在記憶體；預設選已採用的，沒有就選第一個。
class DayPlansView extends ConsumerWidget {
  final DayBody body;
  final DayPlans plans;

  /// 這一天的識別（檔案路徑、區塊、序號），用來各自記住選到的方案
  final String dayKey;
  final String? sourcePath;
  final AdoptPlanCallback onAdopt;

  /// 畫選到的方案（共用項目加方案內容）的內容
  final Widget Function(PlanView view) contentBuilder;

  const DayPlansView({
    super.key,
    required this.body,
    required this.plans,
    required this.dayKey,
    required this.sourcePath,
    required this.onAdopt,
    required this.contentBuilder,
  });

  Widget _content(DayPlan plan, DayPlan? sub) {
    final view = body.planView(plan, sub: sub);
    if (view.body.blocks.isEmpty) return const SizedBox.shrink();
    return contentBuilder(view);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(dayPlanSelectionProvider);
    final notifier = ref.read(dayPlanSelectionProvider.notifier);
    final all = plans.plans;
    final (plan: selected, :sub) = selectedDayPlan(plans, selection, dayKey);
    final subKey = '$dayKey#sub';
    final theme = Theme.of(context);

    return Column(
      key: const Key('day-plans'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<String>(
          key: const Key('plan-switch'),
          showSelectedIcon: false,
          segments: [
            for (final p in all)
              ButtonSegment(
                value: p.id,
                label: Text('Plan ${p.id}'),
                icon: p.adopted ? const Icon(Icons.check, size: 18) : null,
              ),
          ],
          selected: {selected.id},
          onSelectionChanged: (v) {
            notifier.select(dayKey, v.first);
            notifier.select(subKey, null);
          },
        ),
        const SizedBox(height: 8),
        _PlanCard(
          body: body,
          plan: sub ?? selected,
          content: _content(selected, sub),
          sourcePath: sourcePath,
          onAdopt: onAdopt,
          header: selected.subPlans.isEmpty
              ? null
              : Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      key: const Key('subplan-all'),
                      label: Text(AppLocalizations.of(context).filterAll),
                      selected: sub == null,
                      onSelected: (_) => notifier.select(subKey, null),
                    ),
                    for (final s in selected.subPlans)
                      ChoiceChip(
                        key: Key('subplan-${s.id}'),
                        label: Text(
                          s.condition == null ? s.id : '${s.id} ${s.condition}',
                        ),
                        avatar: s.adopted ? const Icon(Icons.check) : null,
                        selected: sub?.id == s.id,
                        onSelected: (_) => notifier.select(subKey, s.id),
                      ),
                  ],
                ),
        ),
        for (final p in all)
          if (p.id != selected.id)
            ExpansionTile(
              key: Key('plan-folded-${p.id}'),
              tilePadding: EdgeInsets.zero,
              title: Text(
                '${p.adopted ? '' : (all.any((x) => x.adopted) ? '${AppLocalizations.of(context).planBackup} ' : '')}'
                'Plan ${p.id}'
                '${p.condition == null ? '' : '（${p.condition}）'}'
                '${p.title.isEmpty ? '' : '：${p.title}'}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              subtitle: Text(
                AppLocalizations.of(
                  context,
                ).plansItemCount(_itemCount(body, p)),
              ),
              children: [
                if (body.planContent(p).isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: VaultMarkdownBlock(
                      data: body.planContent(p),
                      sourcePath: sourcePath,
                    ),
                  ),
              ],
            ),
      ],
    );
  }
}

/// 方案底下的項目數（含子項目）
int _itemCount(DayBody body, DayPlan plan) =>
    body.planEnd(plan) - plan.index - 1;

class _PlanCard extends StatelessWidget {
  final DayBody body;
  final DayPlan plan;
  final String? sourcePath;
  final AdoptPlanCallback onAdopt;
  final Widget? header;
  final Widget content;

  const _PlanCard({
    required this.body,
    required this.plan,
    required this.sourcePath,
    required this.onAdopt,
    required this.header,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: Key('plan-card-${plan.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (header != null) ...[header!, const SizedBox(height: 8)],
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Plan ${plan.id}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                InkWell(
                  key: Key('plan-adopt-${plan.id}'),
                  onTap: () => onAdopt(
                    plan.index,
                    body.blocks[plan.index].lines,
                    !plan.adopted,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: plan.adopted,
                        onChanged: (v) => onAdopt(
                          plan.index,
                          body.blocks[plan.index].lines,
                          v ?? false,
                        ),
                      ),
                      Text(AppLocalizations.of(context).plansAdopt),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ],
            ),
            if (plan.condition != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Chip(
                  key: const Key('plan-condition'),
                  avatar: const Icon(Icons.help_outline, size: 18),
                  label: Text(plan.condition!),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            if (plan.title.isNotEmpty)
              VaultMarkdownBlock(data: plan.title, sourcePath: sourcePath),
            content,
          ],
        ),
      ),
    );
  }
}
