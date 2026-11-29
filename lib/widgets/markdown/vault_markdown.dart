import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/wikilink/wikilink_preprocessor.dart';
import 'package:vault_trip/widgets/markdown/open_wikilink.dart';

/// 支援 `[[ ]]` 內部連結的 [MarkdownBlock]
class VaultMarkdownBlock extends ConsumerWidget {
  final String data;

  /// 內容所在筆記的絕對路徑
  final String? sourcePath;

  const VaultMarkdownBlock({
    super.key,
    required this.data,
    required this.sourcePath,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MarkdownBlock(
      data: preprocessWikiLinks(data),
      generator: _buildGenerator(context, ref, sourcePath),
    );
  }
}

/// 支援 `[[ ]]` 內部連結的 [MarkdownWidget]
class VaultMarkdownWidget extends ConsumerWidget {
  final String data;

  /// 內容所在筆記的絕對路徑
  final String? sourcePath;
  final EdgeInsetsGeometry? padding;
  final TocController? tocController;

  const VaultMarkdownWidget({
    super.key,
    required this.data,
    required this.sourcePath,
    this.padding,
    this.tocController,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MarkdownWidget(
      data: preprocessWikiLinks(data),
      padding: padding,
      tocController: tocController,
      markdownGenerator: _buildGenerator(context, ref, sourcePath),
    );
  }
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
