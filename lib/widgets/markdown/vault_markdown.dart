import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/wikilink/wikilink_preprocessor.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/widgets/markdown/bare_url_syntax.dart';
import 'package:vault_trip/widgets/markdown/open_wikilink.dart';
import 'package:vault_trip/widgets/markdown/safe_content.dart';
import 'package:vault_trip/widgets/markdown/scrollable_table.dart';

/// 支援 `[[ ]]` 內部連結的 [MarkdownBlock]
class VaultMarkdownBlock extends ConsumerWidget {
  final String data;

  /// 內容所在筆記的絕對路徑
  final String? sourcePath;

  /// 可以選取文字（預設）。選取會吃掉點擊，外面要接點擊（例如整列可點）時設成 false，
  /// 連結仍然可以點。
  final bool selectable;

  const VaultMarkdownBlock({
    super.key,
    required this.data,
    required this.sourcePath,
    this.selectable = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LegacyMaterial(
      child: MarkdownBlock(
        data: preprocessWikiLinks(data),
        selectable: selectable,
        config: _buildConfig(context, sourcePath),
        generator: _buildGenerator(context, ref, sourcePath),
      ),
    );
  }
}

/// 支援 `[[ ]]` 內部連結的 [MarkdownWidget]
class VaultMarkdownWidget extends ConsumerStatefulWidget {
  final String data;

  /// 內容所在筆記的絕對路徑
  final String? sourcePath;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;

  /// 顯示後要捲動到的標題，格式為 `#標題` 或 `#A#B`；空字串表示不捲動
  final String subpath;

  const VaultMarkdownWidget({
    super.key,
    required this.data,
    required this.sourcePath,
    this.padding,
    this.physics,
    this.subpath = '',
  });

  @override
  ConsumerState<VaultMarkdownWidget> createState() =>
      _VaultMarkdownWidgetState();
}

class _VaultMarkdownWidgetState extends ConsumerState<VaultMarkdownWidget> {
  final _tocController = TocController();

  @override
  void initState() {
    super.initState();
    if (widget.subpath.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSubpath());
    }
  }

  @override
  void dispose() {
    _tocController.dispose();
    super.dispose();
  }

  void _scrollToSubpath() {
    if (!mounted) return;
    final tocList = _tocController.tocList;
    final index = findHeadingIndex([
      for (final toc in tocList)
        (
          level: int.parse(toc.node.headingConfig.tag.substring(1)),
          text: toc.node.childrenSpan.toPlainText(),
        ),
    ], widget.subpath);
    if (index != null) _tocController.jumpToIndex(tocList[index].widgetIndex);
  }

  @override
  Widget build(BuildContext context) {
    return LegacyMaterial(
      child: MarkdownWidget(
        data: preprocessWikiLinks(widget.data),
        padding: widget.padding,
        physics: widget.physics,
        tocController: _tocController,
        config: _buildConfig(context, widget.sourcePath),
        markdownGenerator: _buildGenerator(context, ref, widget.sourcePath),
      ),
    );
  }
}

/// 遠端圖片與連結見 [safeContentConfigs]；寬表格可左右捲動；深色主題改用深色樣式，
/// 否則行內程式碼、引用區塊等會是淺色底配淺色字
MarkdownConfig _buildConfig(BuildContext context, String? sourcePath) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final base = isDark
      ? MarkdownConfig.darkConfig
      : MarkdownConfig.defaultConfig;
  return base.copy(
    configs: [
      ...safeContentConfigs(context, base, sourcePath: sourcePath),
      TableConfig(
        defaultColumnWidth: const LimitedColumnWidth(),
        wrapper: (table) => ScrollableTable(child: table),
      ),
    ],
  );
}

MarkdownGenerator _buildGenerator(
  BuildContext context,
  WidgetRef ref,
  String? sourcePath,
) {
  // 索引尚未載入時先當成一般連結，點擊時會再解析一次
  final index = ref.watch(wikiLinkIndexProvider).value;
  final theme = Theme.of(context);

  return MarkdownGenerator(
    inlineSyntaxList: [BareUrlSyntax()],
    generators: [
      SpanNodeGeneratorWithTag(
        tag: MarkdownTag.a.name,
        generator: (element, config, visitor) {
          final target = decodeWikiLinkHref(element.attributes['href'] ?? '');
          if (target == null) return LinkNode(element.attributes, config.a);

          final isResolved =
              index == null ||
              index.resolve(target.path, sourcePath: sourcePath) != null;
          final color = isResolved
              ? theme.colorScheme.primary
              : theme.disabledColor;
          return LinkNode(
            element.attributes,
            LinkConfig(
              style: TextStyle(
                color: color,
                decoration: TextDecoration.underline,
                decorationColor: color,
              ),
              onTap: (_) =>
                  openWikiLink(context, target, sourcePath: sourcePath),
            ),
          );
        },
      ),
    ],
  );
}
