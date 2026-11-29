import 'package:figma_tokens_gen/core.dart';
import 'package:material_ui/material_ui.dart';

import 'code_view.dart';
import 'sample_tokens.dart';
import 'swatch_grid.dart';

/// Width below which the editor and the output stack instead of sitting
/// side by side.
const double _narrow = 900;

/// Which built-in emitter the playground is running.
enum _Target {
  colors('Constants', DartColorsEmitter.defaultClassName),
  themeExtension('ThemeExtension', ThemeExtensionEmitter.defaultClassName);

  const _Target(this.label, this.defaultClassName);

  final String label;
  final String defaultClassName;
}

/// The whole demo: a token document on the left, what the generator makes of
/// it on the right, re-rendered on every keystroke.
class PlaygroundPage extends StatefulWidget {
  /// Creates the playground.
  const PlaygroundPage({super.key});

  @override
  State<PlaygroundPage> createState() => _PlaygroundPageState();
}

class _PlaygroundPageState extends State<PlaygroundPage> {
  static const _parser = TokenParser();

  final TextEditingController _json = TextEditingController(text: sampleTokens);
  final TextEditingController _className = TextEditingController(
    text: DartColorsEmitter.defaultClassName,
  );

  bool _palettes = true;
  _Target _target = _Target.colors;
  TokenSet _tokens = const TokenSet([]);
  String _source = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _json.addListener(_regenerate);
    _className.addListener(_regenerate);
    _regenerate();
  }

  @override
  void dispose() {
    _json.dispose();
    _className.dispose();
    super.dispose();
  }

  /// Runs the package over the current text. The same parser and emitter the
  /// command-line tool uses — only [TokenConverter], which reads and writes
  /// files, is missing from `package:figma_tokens_gen/core.dart`.
  void _regenerate() {
    final name = _className.text.trim();
    final className = name.isEmpty ? _target.defaultClassName : name;
    final TokenEmitter emitter = switch (_target) {
      _Target.colors => DartColorsEmitter(
        className: className,
        emitPalettes: _palettes,
      ),
      _Target.themeExtension => ThemeExtensionEmitter(className: className),
    };

    try {
      final tokens = _parser.parseJson(_json.text);
      setState(() {
        _tokens = tokens;
        _source = emitter.emit(tokens);
        _error = null;
      });
    } on TokenParseException catch (e) {
      setState(() {
        _tokens = const TokenSet([]);
        _source = '';
        _error = e.message;
      });
    }
  }

  void _reset() {
    _json.text = sampleTokens;
    setState(() {
      _target = _Target.colors;
      _palettes = true;
    });
    _className.text = _target.defaultClassName;
    _regenerate();
  }

  /// Switches emitter, carrying a class name the user chose themselves but
  /// replacing one that was only the other emitter's default.
  void _retarget(_Target target) {
    setState(() => _target = target);
    if (_className.text.trim() ==
        _Target.values
            .firstWhere((other) => other != target)
            .defaultClassName) {
      _className.text = target.defaultClassName;
    }
    _regenerate();
  }

  @override
  Widget build(BuildContext context) {
    final editor = _Editor(
      controller: _json,
      className: _className,
      target: _target,
      onTargetChanged: _retarget,
      palettes: _palettes,
      onPalettesChanged: (value) {
        setState(() => _palettes = value);
        _regenerate();
      },
      onReset: _reset,
    );
    final output = _Output(tokens: _tokens, source: _source, error: _error);

    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= _narrow
          ? Row(
              children: [
                Expanded(flex: 4, child: editor),
                const VerticalDivider(width: 1),
                Expanded(flex: 5, child: output),
              ],
            )
          : Column(
              children: [
                SizedBox(height: 320, child: editor),
                const Divider(height: 1),
                Expanded(child: output),
              ],
            ),
    );
  }
}

class _Editor extends StatelessWidget {
  const _Editor({
    required this.controller,
    required this.className,
    required this.target,
    required this.onTargetChanged,
    required this.palettes,
    required this.onPalettesChanged,
    required this.onReset,
  });

  final TextEditingController controller;
  final TextEditingController className;
  final _Target target;
  final ValueChanged<_Target> onTargetChanged;
  final bool palettes;
  final ValueChanged<bool> onPalettesChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Figma token JSON',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              TextButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Reset'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: SegmentedButton<_Target>(
            segments: [
              for (final value in _Target.values)
                ButtonSegment(value: value, label: Text(value.label)),
            ],
            selected: {target},
            showSelectedIcon: false,
            onSelectionChanged: (selection) => onTargetChanged(selection.first),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: className,
                  decoration: const InputDecoration(
                    labelText: 'Class name',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Tooltip(
                message: target == _Target.colors
                    ? 'Also emit Map<String, Color> palettes'
                    : 'Palettes belong to the constants emitter',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Palettes'),
                    Switch(
                      value: palettes && target == _Target.colors,
                      onChanged: target == _Target.colors
                          ? onPalettesChanged
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: TextField(
              controller: controller,
              expands: true,
              maxLines: null,
              minLines: null,
              textAlignVertical: TextAlignVertical.top,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.4,
              ),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
                hintText: 'Paste a Figma token export…',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Output extends StatelessWidget {
  const _Output({
    required this.tokens,
    required this.source,
    required this.error,
  });

  final TokenSet tokens;
  final String source;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final problem = error;
    if (problem != null) {
      return _Notice(
        icon: Icons.error_outline,
        color: theme.colorScheme.error,
        message: problem,
      );
    }

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: TabBar(
                  tabs: [
                    Tab(text: 'Colours'),
                    Tab(text: 'Generated Dart'),
                  ],
                ),
              ),
              // On a phone the two tabs need the whole width; the count is
              // the first thing to give up.
              if (MediaQuery.sizeOf(context).width >= _narrow / 2)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    '${tokens.colorCount} colours · '
                    '${tokens.categories.length} categories',
                    style: theme.textTheme.labelMedium,
                  ),
                ),
            ],
          ),
          if (tokens.warnings.isNotEmpty)
            _Notice(
              icon: Icons.warning_amber_outlined,
              color: theme.colorScheme.tertiary,
              message: tokens.warnings.join('\n'),
              dense: true,
            ),
          Expanded(
            child: TabBarView(
              children: [
                SwatchGrid(tokens: tokens),
                CodeView(source: source),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.message,
    this.dense = false,
  });

  final IconData icon;
  final Color color;
  final String message;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );

    final padded = Padding(padding: const EdgeInsets.all(16), child: content);
    return dense ? padded : Center(child: SingleChildScrollView(child: padded));
  }
}
