import 'package:material_ui/material_ui.dart';

class PathContainer extends StatelessWidget {
  final String? path;

  const PathContainer({super.key, required this.path});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        path ?? '未選擇',
        style: TextStyle(
          fontSize: 16,
          color: path == null ? Colors.grey : scheme.onSurface,
        ),
      ),
    );
  }
}
