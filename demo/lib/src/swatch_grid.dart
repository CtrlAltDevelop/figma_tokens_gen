import 'package:figma_tokens_gen/core.dart';
import 'package:material_ui/material_ui.dart';

/// Every parsed token as a swatch, grouped by category.
class SwatchGrid extends StatelessWidget {
  /// Creates the swatch pane.
  const SwatchGrid({required this.tokens, super.key});

  /// The parsed token set.
  final TokenSet tokens;

  @override
  Widget build(BuildContext context) {
    if (tokens.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No colour tokens in this document yet.'),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        for (final category in tokens.categories)
          if (category.isNotEmpty) _Category(category: category),
      ],
    );
  }
}

class _Category extends StatelessWidget {
  const _Category({required this.category});

  final TokenCategory category;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(category.name, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final token in category.tokens)
                _Swatch(category: category.name, token: token),
            ],
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.category, required this.token});

  final String category;
  final ColorToken token;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message:
          '${Naming.memberName(category, token.name)}\n'
          'Color(${token.hexLiteral})',
      child: SizedBox(
        width: 136,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 56,
              decoration: BoxDecoration(
                color: Color(token.argb),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.dividerColor),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              token.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            Text(
              token.hexLiteral,
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
