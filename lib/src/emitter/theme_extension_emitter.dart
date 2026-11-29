import '../models/color_token.dart';
import '../naming.dart';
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
    final groups = _groupsOf(tokens);
    final fields = [for (final group in groups) ...group.fields];

    final buffer = StringBuffer();
    writePreamble(
      buffer,
      materialImport: materialImport,
      ignoreForFile: 'constant_identifier_names, non_constant_identifier_names',
      header: header,
    );
    _writeClass(buffer, groups: groups, fields: fields);
    buffer.writeln();
    _writeContextExtension(buffer);
    return buffer.toString();
  }

  /// Every token as a field name nothing else has claimed, kept in its
  /// category so the generated fields stay grouped the way they were authored.
  List<_Group> _groupsOf(TokenSet tokens) {
    final taken = <String>{};
    final groups = <_Group>[];
    for (final category in tokens.categories) {
      if (category.isEmpty) continue;
      // Converted once for the whole category rather than once per token.
      final categoryPart = Naming.toLowerCamelCase(category.name);
      final fields = <_Field>[];
      for (final token in category.tokens) {
        final requested = orFallback(
          Naming.memberNameOf(categoryPart, token.name),
          'color',
        );
        final name = uniqueName(requested, taken);
        fields.add(
          _Field(
            name: name,
            token: token,
            note: name == requested ? null : renameNote('  ', token.name, name),
          ),
        );
      }
      groups.add(_Group(category: category.name, fields: fields));
    }
    return groups;
  }

  void _writeClass(
    StringBuffer buffer, {
    required List<_Group> groups,
    required List<_Field> fields,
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
      buffer.writeln('    ${field.name}: Color(${field.token.hexLiteral}),');
    }
    buffer
      ..writeln('  );')
      ..writeln();

    for (final group in groups) {
      buffer.writeln('  // ${group.category}');
      for (final field in group.fields) {
        if (field.note != null) buffer.write(field.note);
        buffer.writeln('  final Color ${field.name};');
      }
      buffer.writeln();
    }

    _writeCopyWith(buffer, fields);
    buffer.writeln();
    _writeLerp(buffer, fields);
    buffer.writeln('}');
  }

  void _writeCopyWith(StringBuffer buffer, List<_Field> fields) {
    buffer
      ..writeln('  @override')
      ..writeln(
        '  $className copyWith('
        '${_named(fields, (f) => '    Color? ${f.name},')}) =>',
      )
      ..writeln('      $className(');
    for (final field in fields) {
      buffer.writeln(
        '        ${field.name}: ${field.name} ?? this.${field.name},',
      );
    }
    buffer.writeln('      );');
  }

  void _writeLerp(StringBuffer buffer, List<_Field> fields) {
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
      buffer.writeln(
        '      ${field.name}: '
        'Color.lerp(${field.name}, other.${field.name}, t)!,',
      );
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
  static String _named(List<_Field> fields, String Function(_Field) line) =>
      fields.isEmpty ? '' : '{\n${fields.map(line).join('\n')}\n  }';
}

/// One token as it will be declared: the field name finally used, the colour,
/// and the note explaining a rename when the name was already taken.
class _Field {
  const _Field({required this.name, required this.token, required this.note});

  final String name;
  final ColorToken token;
  final String? note;
}

/// The fields authored under one category.
class _Group {
  const _Group({required this.category, required this.fields});

  final String category;
  final List<_Field> fields;
}
