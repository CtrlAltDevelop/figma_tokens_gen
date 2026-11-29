import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The generated Dart source, with a button that copies it.
class CodeView extends StatelessWidget {
  /// Creates the code pane.
  const CodeView({required this.source, super.key});

  /// The emitted Dart file.
  final String source;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: SelectableText(
              source,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.5,
              ),
            ),
          ),
        ),
        Positioned(top: 8, right: 8, child: _CopyButton(source: source)),
      ],
    );
  }
}

class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.source});

  final String source;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.source));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    onPressed: _copy,
    icon: Icon(_copied ? Icons.check : Icons.copy, size: 18),
    label: Text(_copied ? 'Copied' : 'Copy'),
  );
}
