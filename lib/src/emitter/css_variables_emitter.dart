import '../flat_tokens.dart';
import '../models/color_token.dart';
import '../naming.dart';
import 'dart_source.dart';
import 'token_emitter.dart';

/// Emits every token as a CSS custom property on `:root`, and each entry of
/// [TokenSet.themes] as a `[data-theme="name"]` block of the values it changes.
///
/// ```css
/// :root {
///   --color-primary: #6750A4;
/// }
/// ```
///
/// Lengths are in `px`, durations in `ms`; a text style becomes one property
/// per part (`--type-body-font-size`).
class CssVariablesEmitter implements TokenEmitter {
  /// Creates an emitter writing [fileName].
  const CssVariablesEmitter({
    this.fileName = defaultFileName,
    this.prefix = '',
    this.darkMediaQuery = false,
  });

  /// Put in front of every property name: `ds` gives `--ds-color-primary`.
  final String prefix;

  /// Also writes the dark theme — the one named `dark`, else the first with
  /// `dark` in its name — under `@media (prefers-color-scheme: dark)`, for
  /// pages that set no `data-theme`.
  final bool darkMediaQuery;

  static const String defaultFileName = 'tokens.css';

  @override
  final String fileName;

  @override
  String emit(TokenSet tokens) {
    final buffer = StringBuffer()
      ..writeln('/* GENERATED CODE - DO NOT MODIFY BY HAND */')
      ..writeln('/* Regenerate with: dart run figma_tokens_gen */');

    // Names are settled on the default theme; a theme looks its values up by
    // token, so both blocks always declare the same property names.
    final taken = <String>{};
    final names = <String, String>{};
    final values = _declarations(tokens);
    for (final key in values.keys) {
      names[key] = uniqueName(_prefixed(prefix, _propertyName(key)), taken);
    }
    _writeBlock(buffer, ':root', {
      for (final entry in values.entries) names[entry.key]!: entry.value,
    });

    // One only: a second block would override the first for every dark page.
    final darkThemes = tokens.themes.keys
        .where((name) => name.toLowerCase().contains('dark'))
        .toList();
    final systemDark = darkThemes.firstWhere(
      (name) => name.toLowerCase() == 'dark',
      orElse: () => darkThemes.isEmpty ? '' : darkThemes.first,
    );

    for (final theme in tokens.themes.entries) {
      final changed = {
        for (final entry in _declarations(theme.value).entries)
          if (names.containsKey(entry.key) && values[entry.key] != entry.value)
            names[entry.key]!: entry.value,
      };
      _writeBlock(
        buffer,
        '[data-theme="${theme.key.replaceAll(RegExp(r'["\\\n\r]'), '')}"]',
        changed,
      );
      if (darkMediaQuery && theme.key == systemDark) {
        buffer
          ..writeln()
          ..writeln('@media (prefers-color-scheme: dark) {');
        _writeBlock(buffer, ':root:not([data-theme])', changed);
        buffer.writeln('}');
      }
    }
    return buffer.toString();
  }

  static String _prefixed(String prefix, String name) {
    final clean = Naming.words(prefix)
        .map((word) => word.toLowerCase())
        .join('-')
        .replaceAll(_illegal, '');
    return clean.isEmpty ? name : '$clean-$name';
  }

  static void _writeBlock(
    StringBuffer buffer,
    String selector,
    Map<String, String> declarations,
  ) {
    buffer
      ..writeln()
      ..writeln('$selector {');
    for (final entry in declarations.entries) {
      buffer.writeln('  --${entry.key}: ${entry.value};');
    }
    buffer.writeln('}');
  }

  static final RegExp _illegal = RegExp('[^a-z0-9-]');

  /// A key is `type \u0000 token path [\u0000 part]`.
  static String _propertyName(String key) {
    final name = key
        .split('\u0000')
        .skip(1)
        .expand(Naming.words)
        .map((word) => word.toLowerCase())
        .join('-')
        .replaceAll(_illegal, '');
    return name.isEmpty ? 'token' : name;
  }

  static Map<String, String> _declarations(TokenSet tokens) {
    final out = <String, String>{};
    for (final token in flattenTokens(tokens)) {
      final key = '${token.type}\u0000${token.name}';
      if (token.type == 'typography') {
        for (final part in (token.value as Map<String, Object>).entries) {
          out['$key\u0000${part.key}'] = _textPart(part.key, part.value);
        }
      } else {
        out[key] = _css(token.type, token.value);
      }
    }
    return out;
  }

  static String _textPart(String part, Object value) => switch (part) {
        'fontFamily' => '"${'$value'.replaceAll(RegExp(r'["\\;{}\n\r]'), '')}"',
        'fontSize' || 'letterSpacing' => _px(value),
        _ => _number(value),
      };

  static String _number(Object value) {
    final text = '$value';
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  static String _px(Object? value) => '${_number(value!)}px';

  static String _css(String type, Object value) {
    switch (type) {
      case 'dimension':
        return _px(value);
      case 'duration':
        return '${_number(value)}ms';
      case 'cubicBezier':
        return 'cubic-bezier(${(value as List).cast<Object>().map(_number).join(', ')})';
      case 'shadow':
        return (value as List)
            .cast<Map<String, Object>>()
            .map(
              (l) => '${_px(l['x'])} ${_px(l['y'])} ${_px(l['blur'])} '
                  '${_px(l['spread'])} ${l['color']}',
            )
            .join(', ');
      case 'border':
        final border = value as Map<String, Object>;
        return '${_px(border['width'])} ${border['style']} ${border['color']}';
      case 'gradient':
        final gradient = value as Map<String, Object>;
        final stops =
            (gradient['stops']! as List).cast<Map<String, Object>>().map((s) {
          final percent = ((s['position']! as double) * 10000).round() / 100;
          return '${s['color']} ${_number(percent)}%';
        }).join(', ');
        final angle = '${_number(gradient['angle']!)}deg';
        return switch (gradient['type']) {
          'radial' => 'radial-gradient(circle, $stops)',
          'sweep' => 'conic-gradient(from $angle, $stops)',
          _ => 'linear-gradient($angle, $stops)',
        };
      default:
        return _number(value);
    }
  }
}

/// Emits every token as a SCSS variable, `$color-primary: #6750A4;`, and each
/// theme's changes as `$dark-color-primary`. Values are written as
/// [CssVariablesEmitter] writes them.
class ScssEmitter implements TokenEmitter {
  /// Creates an emitter writing [fileName].
  const ScssEmitter({this.fileName = defaultFileName, this.prefix = ''});

  /// The file this emitter writes.
  static const String defaultFileName = '_tokens.scss';

  /// Put in front of every variable name.
  final String prefix;

  @override
  final String fileName;

  @override
  String emit(TokenSet tokens) {
    final buffer = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln('// Regenerate with: dart run figma_tokens_gen');
    final taken = <String>{};
    final names = <String, String>{};
    // A SCSS identifier may not open with a digit.
    String declare(String name) => uniqueName(
          name.startsWith(RegExp('[0-9]')) ? '_$name' : name,
          taken,
        );

    final values = CssVariablesEmitter._declarations(tokens);
    for (final entry in values.entries) {
      names[entry.key] = declare(
        CssVariablesEmitter._prefixed(
          prefix,
          CssVariablesEmitter._propertyName(entry.key),
        ),
      );
      buffer.writeln('\$${names[entry.key]}: ${entry.value};');
    }
    for (final theme in tokens.themes.entries) {
      final themed = CssVariablesEmitter._declarations(theme.value);
      for (final entry in themed.entries) {
        final name = names[entry.key];
        if (name == null || values[entry.key] == entry.value) continue;
        final scoped = declare(CssVariablesEmitter._prefixed(theme.key, name));
        buffer.writeln('\$$scoped: ${entry.value};');
      }
    }
    return buffer.toString();
  }
}
