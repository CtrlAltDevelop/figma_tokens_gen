import '../models/color_token.dart';
import '../naming.dart';
import 'dart_source.dart';
import 'token_emitter.dart';

/// Emits a Flutter `Color` constant class, and optionally a companion class of
/// `Map<String, Color>` palettes for lookup by name.
class DartColorsEmitter implements TokenEmitter {
  const DartColorsEmitter({
    this.className = defaultClassName,
    this.paletteClassName = defaultPaletteClassName,
    this.fileName = defaultFileName,
    this.materialImport = defaultMaterialImport,
    this.emitPalettes = true,
    this.header,
    this.emitSwatches = false,
  });

  static const String defaultClassName = 'AppColors';
  static const String defaultPaletteClassName = 'AppColorPalette';
  static const String defaultFileName = 'app_colors.dart';

  /// Flutter 3.47 moved the Material widgets into their own `material_ui`
  /// package; `dart fix --code=migrate_design_widgets` rewrites imports to it.
  static const String defaultMaterialImport = materialUiImport;

  /// The pre-3.47 import, for projects that have not migrated yet.
  static const String legacyMaterialImport = flutterMaterialImport;

  final String className;
  final String paletteClassName;

  /// The import the generated file uses to get `Color`.
  ///
  /// Defaults to [defaultMaterialImport]. Set it to [legacyMaterialImport] on
  /// a project still importing `package:flutter/material.dart`.
  final String materialImport;

  @override
  final String fileName;

  /// Whether to also emit the `Map<String, Color>` palette class.
  final bool emitPalettes;

  /// Whether to also declare a `MaterialColor` for every group of shades —
  /// tokens named `50`, `100` … `900` that include a `500`. `blue/500` in
  /// `color` gives `colorBlueSwatch`.
  final bool emitSwatches;

  /// Replaces the default doc comment at the top of the file.
  final String? header;

  @override
  String emit(TokenSet tokens) {
    final buffer = StringBuffer();
    writePreamble(
      buffer,
      materialImport: materialImport,
      ignoreForFile: 'constant_identifier_names',
      header: header,
    );
    _writeConstantsClass(buffer, tokens);
    if (emitPalettes) {
      buffer.writeln();
      _writePaletteClass(buffer, tokens);
    }
    return buffer.toString();
  }

  void _writeConstantsClass(StringBuffer buffer, TokenSet tokens) {
    buffer
      ..writeln('abstract final class $className {')
      ..write(_membersOf(tokens))
      ..writeln('}');
  }

  String _membersOf(TokenSet tokens) {
    final buffer = StringBuffer();
    final taken = {...objectMembers};
    var first = true;
    for (final category in tokens.categories) {
      if (category.isEmpty) continue;
      if (!first) buffer.writeln();
      first = false;
      buffer.writeln('  // ${commentSafe(category.name)}');
      // Converted once for the whole category rather than once per token.
      final categoryPart = Naming.toLowerCamelCase(category.name);
      for (final token in category.tokens) {
        final requested = orFallback(
          Naming.memberNameOf(categoryPart, token.name),
          'color',
        );
        final name = uniqueName(requested, taken);
        if (name != requested) {
          buffer.write(renameNote('  ', token.name, name));
        }
        buffer.writeln(
          '  static const Color $name = Color(${token.hexLiteral});',
        );
      }
    }
    if (emitSwatches) _writeSwatches(buffer, tokens, taken);
    return buffer.toString();
  }

  static const Set<String> _shades = {
    '50', '100', '200', '300', '400', '500', '600', '700', '800', '900', //
  };

  void _writeSwatches(
    StringBuffer buffer,
    TokenSet tokens,
    Set<String> taken,
  ) {
    for (final category in tokens.categories) {
      final groups = <String, Map<String, ColorToken>>{};
      for (final token in category.tokens) {
        final slash = token.name.lastIndexOf('/');
        final shade = token.name.substring(slash + 1);
        if (!_shades.contains(shade)) continue;
        final group = slash < 0 ? '' : token.name.substring(0, slash);
        groups.putIfAbsent(group, () => {})[shade] = token;
      }
      for (final MapEntry(key: group, value: shades) in groups.entries) {
        final primary = shades['500'];
        if (primary == null) continue;
        final base = orFallback(
          Naming.memberName(category.name, group),
          'color',
        );
        final name = uniqueName('${base}Swatch', taken);
        buffer
          ..writeln()
          ..writeln(
            '  static const MaterialColor $name = '
            'MaterialColor(${primary.hexLiteral}, <int, Color>{',
          );
        for (final shade in _shades) {
          final token = shades[shade];
          if (token != null) {
            buffer.writeln('    $shade: Color(${token.hexLiteral}),');
          }
        }
        buffer.writeln('  });');
      }
    }
  }

  void _writePaletteClass(StringBuffer buffer, TokenSet tokens) {
    buffer
      ..writeln('/// The same tokens grouped by category, for lookup by name.')
      ..writeln('abstract final class $paletteClassName {');

    var first = true;
    final takenFields = {...objectMembers};
    for (final category in tokens.categories) {
      if (category.isEmpty) continue;
      if (!first) buffer.writeln();
      first = false;
      // Categories `Primary` and `primary` are distinct in the JSON but both
      // camel-case to `primary`, and a name with no letters or digits at all
      // camel-cases to nothing — neither may reach the output as it is.
      final requested = orFallback(
        Naming.toLowerCamelCase(category.name),
        'category',
      );
      final field = uniqueName(requested, takenFields);
      buffer.writeln(
        '  /// Tokens under the `${commentSafe(category.name)}` category.',
      );
      if (field != requested) {
        buffer.write(
          renameNote('  ', category.name, field, against: 'category'),
        );
      }
      buffer.writeln('  static const Map<String, Color> $field = {');
      final taken = <String>{};
      for (final token in category.tokens) {
        final requested = Naming.toLowerCamelCaseLabel(token.name);
        final key = uniqueName(requested, taken);
        if (key != requested) {
          buffer.write(renameNote('    ', token.name, key));
        }
        buffer.writeln(
          "    '${escapeLiteral(key)}': Color(${token.hexLiteral}),",
        );
      }
      buffer.writeln('  };');
    }

    buffer.writeln('}');
  }
}
