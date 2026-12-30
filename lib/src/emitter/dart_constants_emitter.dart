import '../models/color_token.dart';
import '../naming.dart';
import 'dart_fields.dart';
import 'dart_source.dart';
import 'token_emitter.dart';

/// Emits every token — spacing, text styles, shadows and the rest, not only
/// colours — as `static const` members of one class:
///
/// ```dart
/// SizedBox(height: AppTokens.space4);
/// ```
///
/// Each entry of [TokenSet.themes] becomes a class of its own beside it
/// (`AppTokensDark`), holding the default's value for any token the theme does
/// not define.
class DartConstantsEmitter implements TokenEmitter {
  /// Creates an emitter writing [className] to [fileName].
  const DartConstantsEmitter({
    this.className = defaultClassName,
    this.fileName = defaultFileName,
    this.materialImport = materialUiImport,
    this.header,
  });

  /// The generated class.
  static const String defaultClassName = 'AppTokens';

  /// The file this emitter writes.
  static const String defaultFileName = 'app_tokens.dart';

  /// Name of the generated class, and the prefix of each theme's.
  final String className;

  /// The import the generated file uses for `Color`, `TextStyle` and so on.
  final String materialImport;

  /// Replaces the default doc comment at the top of the file.
  final String? header;

  @override
  final String fileName;

  @override
  String emit(TokenSet tokens) {
    final buffer = StringBuffer();
    writePreamble(
      buffer,
      materialImport: materialImport,
      ignoreForFile: 'constant_identifier_names, non_constant_identifier_names',
      header: header,
    );
    final groups = groupsOf(tokens);
    _writeClass(buffer, className, groups, const {});
    final taken = <String>{className};
    for (final theme in tokens.themes.entries) {
      final suffix = orFallback(Naming.toUpperCamelCase(theme.key), 'Theme');
      buffer.writeln();
      _writeClass(
        buffer,
        uniqueName('$className$suffix', taken),
        groups,
        literalsOf(theme.value),
      );
    }
    return buffer.toString();
  }

  static void _writeClass(
    StringBuffer buffer,
    String name,
    List<Group> groups,
    Map<String, String> overrides,
  ) {
    buffer.writeln('abstract final class $name {');
    for (final group in groups) {
      if (group != groups.first) buffer.writeln();
      buffer.writeln('  // ${commentSafe(group.category)}');
      for (final field in group.fields) {
        if (field.note != null) buffer.write(field.note);
        buffer.writeln(
          '  static const ${field.kind.dartType} ${field.name} = '
          '${overrides[field.key] ?? field.literal};',
        );
      }
    }
    buffer.writeln('}');
  }
}
