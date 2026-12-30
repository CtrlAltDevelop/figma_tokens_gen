import '../models/color_token.dart';
import '../naming.dart';
import 'dart_fields.dart';
import 'dart_source.dart';
import 'token_emitter.dart';

/// Emits a Flutter [`ThemeExtension`][1] carrying every colour token, so the
/// palette travels with the theme instead of being read from constants.
///
/// Where [DartColorsEmitter] gives you `AppColors.primaryMain`, this gives you
/// `context.appColorsTheme.primaryMain`, which a `MaterialApp` can swap for
/// light and dark without the widget tree knowing:
///
/// ```dart
/// MaterialApp(
///   theme: ThemeData(extensions: const [AppColorsTheme.figma]),
///   darkTheme: ThemeData(
///     extensions: [AppColorsTheme.figma.copyWith(surfacePage: Colors.black)],
///   ),
/// );
/// ```
///
/// The exported values are kept as `AppColorsTheme.figma`, the generated
/// `copyWith` covers every token, and `lerp` interpolates them all, so a
/// theme change animates like the rest of Material.
///
/// Spacing, sizing and radius tokens become `double` fields, typography
/// tokens `TextStyle`, shadow tokens `List<BoxShadow>`; `lerp` interpolates
/// each with the matching Flutter function. Each entry of [TokenSet.themes]
/// becomes another const instance beside `figma` — `AppColorsTheme.dark` —
/// holding that theme's values, with the default theme's value for any token
/// the theme does not define.
///
/// [1]: https://api.flutter.dev/flutter/material/ThemeExtension-class.html
class ThemeExtensionEmitter implements TokenEmitter {
  /// Creates an emitter. [className] names the generated extension class and
  /// decides the `BuildContext` getter: `AppColorsTheme` gives
  /// `context.appColorsTheme`.
  const ThemeExtensionEmitter({
    this.className = defaultClassName,
    this.fileName = defaultFileName,
    this.materialImport = materialUiImport,
    this.header,
  });

  /// The instance holding the default theme's values.
  static const String figmaInstance = 'figma';

  /// The generated `ThemeExtension` subclass.
  static const String defaultClassName = 'AppColorsTheme';

  /// The file this emitter writes.
  static const String defaultFileName = 'app_colors_theme.dart';

  /// The import the generated file uses for `Color` and `ThemeExtension`.
  ///
  /// Defaults to `package:material_ui/material_ui.dart`. Pass
  /// [DartColorsEmitter.legacyMaterialImport] on a project still importing
  /// `package:flutter/material.dart`.
  final String materialImport;

  /// Name of the generated `ThemeExtension` subclass.
  final String className;

  @override
  final String fileName;

  /// Replaces the default doc comment at the top of the file.
  final String? header;

  @override
  String emit(TokenSet tokens) {
    final themeNames = <String>{figmaInstance, ...objectMembers};
    final themes = {
      for (final entry in tokens.themes.entries)
        uniqueName(
          orFallback(Naming.toLowerCamelCase(entry.key), 'theme'),
          themeNames,
        ): literalsOf(entry.value),
    };
    // A field may not share its name with a member or a theme instance.
    final groups = groupsOf(
      tokens,
      reserved: {'type', 'copyWith', 'lerp', ...themeNames},
    );
    final fields = [for (final group in groups) ...group.fields];

    final buffer = StringBuffer();
    writePreamble(
      buffer,
      materialImport: materialImport,
      ignoreForFile: 'constant_identifier_names, non_constant_identifier_names',
      header: header,
    );
    _writeClass(buffer, groups: groups, fields: fields, themes: themes);
    buffer.writeln();
    _writeContextExtension(buffer);
    return buffer.toString();
  }

  void _writeClass(
    StringBuffer buffer, {
    required List<Group> groups,
    required List<Field> fields,
    required Map<String, Map<String, String>> themes,
  }) {
    buffer
      ..writeln('@immutable')
      ..writeln('class $className extends ThemeExtension<$className> {')
      ..writeln(
        '  const $className('
        '${_named(fields, (f) => '    required this.${f.name},')});',
      )
      ..writeln()
      ..writeln('  /// The values exactly as exported from Figma.')
      ..writeln('  static const $className figma = $className(');
    for (final field in fields) {
      buffer.writeln('    ${field.name}: ${field.literal},');
    }
    buffer
      ..writeln('  );')
      ..writeln();

    for (final theme in themes.entries) {
      final name = theme.key;
      buffer
        ..writeln('  /// The `$name` theme, over the default theme\'s values.')
        ..writeln('  static const $className $name = $className(');
      for (final field in fields) {
        buffer.writeln(
          '    ${field.name}: ${theme.value[field.key] ?? field.literal},',
        );
      }
      buffer
        ..writeln('  );')
        ..writeln();
    }

    for (final group in groups) {
      buffer.writeln('  // ${commentSafe(group.category)}');
      for (final field in group.fields) {
        if (field.note != null) buffer.write(field.note);
        buffer.writeln('  final ${field.kind.dartType} ${field.name};');
      }
      buffer.writeln();
    }

    _writeCopyWith(buffer, fields);
    buffer.writeln();
    _writeLerp(buffer, fields);
    buffer.writeln('}');
  }

  void _writeCopyWith(StringBuffer buffer, List<Field> fields) {
    buffer
      ..writeln('  @override')
      ..writeln(
        '  $className copyWith('
        '${_named(fields, (f) => '    ${f.kind.dartType}? ${f.name},')}) =>',
      )
      ..writeln('      $className(');
    for (final field in fields) {
      buffer.writeln(
        '        ${field.name}: ${field.name} ?? this.${field.name},',
      );
    }
    buffer.writeln('      );');
  }

  void _writeLerp(StringBuffer buffer, List<Field> fields) {
    buffer
      ..writeln('  @override')
      ..writeln(
        '  $className lerp(ThemeExtension<$className>? other, double t) {',
      )
      // A theme may hold another extension of the same type parameter; Flutter
      // calls lerp with whatever it finds, so the cast has to be checked.
      ..writeln('    if (other is! $className) return this;')
      ..writeln('    return $className(');
    for (final field in fields) {
      buffer.writeln('      ${field.name}: ${field.kind.lerp(field.name)},');
    }
    buffer
      ..writeln('    );')
      ..writeln('  }');
  }

  void _writeContextExtension(StringBuffer buffer) {
    final getter = orFallback(Naming.toLowerCamelCase(className), 'colors');
    buffer
      ..writeln('/// `context.$getter`, in place of')
      ..writeln('/// `Theme.of(context).extension<$className>()!`.')
      ..writeln('///')
      ..writeln('/// Falls back to [$className.figma] when the theme carries')
      ..writeln('/// no $className, so a widget never reads a null palette.')
      ..writeln('extension ${className}Context on BuildContext {')
      ..writeln('  /// The colour tokens this theme carries.')
      ..writeln('  $className get $getter =>')
      ..writeln(
        '      Theme.of(this).extension<$className>() ?? $className.figma;',
      )
      ..writeln('}');
  }

  /// The named-parameter block, or nothing at all: `({})` does not parse, and
  /// a token set can legitimately be empty when the library is driven
  /// directly.
  static String _named(List<Field> fields, String Function(Field) line) =>
      fields.isEmpty ? '' : '{\n${fields.map(line).join('\n')}\n  }';
}
