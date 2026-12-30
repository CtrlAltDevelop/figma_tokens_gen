import '../models/color_token.dart';
import '../naming.dart';
import '../token_parser.dart';
import 'dart_source.dart';
import 'token_emitter.dart';

/// Emits a `ColorScheme` and a `ThemeData` for the default theme and for each
/// entry of [TokenSet.themes].
///
/// A colour token fills a `ColorScheme` role when its full name (`on/primary`)
/// or its name within its category (`color/on-primary`) is the role's name. The
/// scheme is seeded from the `primary` role, or the first colour without one,
/// so unnamed roles are derived by Material. A theme whose name contains `dark`
/// is `Brightness.dark`.
class MaterialThemeEmitter implements TokenEmitter {
  const MaterialThemeEmitter({
    this.className = defaultClassName,
    this.fileName = defaultFileName,
    this.materialImport = materialUiImport,
    this.header,
  });

  static const String defaultClassName = 'AppTheme';
  static const String defaultFileName = 'app_theme.dart';

  final String className;
  final String materialImport;
  final String? header;

  @override
  final String fileName;

  static const List<String> _roles = [
    'primary',
    'onPrimary',
    'primaryContainer',
    'onPrimaryContainer',
    'secondary',
    'onSecondary',
    'secondaryContainer',
    'onSecondaryContainer',
    'tertiary',
    'onTertiary',
    'tertiaryContainer',
    'onTertiaryContainer',
    'error',
    'onError',
    'errorContainer',
    'onErrorContainer',
    'surface',
    'onSurface',
    'onSurfaceVariant',
    'surfaceDim',
    'surfaceBright',
    'surfaceContainerLowest',
    'surfaceContainerLow',
    'surfaceContainer',
    'surfaceContainerHigh',
    'surfaceContainerHighest',
    'outline',
    'outlineVariant',
    'shadow',
    'scrim',
    'inverseSurface',
    'onInverseSurface',
    'inversePrimary',
    'surfaceTint',
  ];

  @override
  String emit(TokenSet tokens) {
    final buffer = StringBuffer();
    writePreamble(
      buffer,
      materialImport: materialImport,
      ignoreForFile: 'constant_identifier_names',
      header: header,
    );
    buffer.writeln('abstract final class $className {');
    final taken = {...objectMembers};
    _writeTheme(buffer, uniqueName('figma', taken), tokens);
    for (final theme in tokens.themes.entries) {
      final name = uniqueName(
        orFallback(Naming.toLowerCamelCase(theme.key), 'theme'),
        taken,
      );
      buffer.writeln();
      _writeTheme(buffer, name, theme.value);
    }
    buffer.writeln('}');
    return buffer.toString();
  }

  void _writeTheme(StringBuffer buffer, String name, TokenSet tokens) {
    final byName = <String, ColorToken>{};
    final byPath = <String, ColorToken>{};
    for (final category in tokens.categories) {
      for (final token in category.tokens) {
        byPath.putIfAbsent(
          Naming.toLowerCamelCase('${category.name}/${token.name}'),
          () => token,
        );
        byName.putIfAbsent(Naming.toLowerCamelCase(token.name), () => token);
      }
    }
    final roles = <String, ColorToken>{
      for (final role in _roles)
        if (byPath[role] ?? byName[role] case final token?) role: token,
    };
    final seed = roles['primary'] ?? byPath.values.firstOrNull;
    if (seed == null) {
      throw const TokenParseException(
        'A Material theme needs at least one colour token.',
      );
    }
    final brightness = name.toLowerCase().contains('dark') ? 'dark' : 'light';

    buffer
      ..writeln(
        '  static final ColorScheme ${name}Scheme = ColorScheme.fromSeed(',
      )
      ..writeln('    seedColor: const Color(${seed.hexLiteral}),')
      ..writeln('    brightness: Brightness.$brightness,');
    for (final role in roles.entries) {
      buffer.writeln('    ${role.key}: const Color(${role.value.hexLiteral}),');
    }
    buffer
      ..writeln('  );')
      ..writeln()
      ..writeln(
        '  static final ThemeData $name = '
        'ThemeData(colorScheme: ${name}Scheme);',
      );
  }
}
