import 'dart:convert';

import '../flat_tokens.dart';
import '../models/color_token.dart';
import 'token_emitter.dart';

/// Emits a reference page of the tokens: one table per token type, with a
/// column per theme.
class MarkdownEmitter implements TokenEmitter {
  /// Creates an emitter writing [fileName].
  const MarkdownEmitter({
    this.fileName = defaultFileName,
    this.title = 'Design tokens',
  });

  /// The file this emitter writes.
  static const String defaultFileName = 'tokens.md';

  /// The page's heading.
  final String title;

  @override
  final String fileName;

  @override
  String emit(TokenSet tokens) {
    final themes = {
      for (final theme in tokens.themes.entries)
        theme.key: {
          for (final t in flattenTokens(theme.value)) (t.type, t.name): t.value,
        },
    };
    final byType = <String, List<FlatToken>>{};
    for (final token in flattenTokens(tokens)) {
      byType.putIfAbsent(token.type, () => []).add(token);
    }

    final buffer = StringBuffer()
      ..writeln('<!-- GENERATED CODE - DO NOT MODIFY BY HAND -->')
      ..writeln('# $title');
    for (final MapEntry(key: type, value: list) in byType.entries) {
      final columns = ['Token', 'Value', ...themes.keys.map(_cell)];
      buffer
        ..writeln()
        ..writeln('## $type')
        ..writeln()
        ..writeln('| ${columns.join(' | ')} |')
        ..writeln('|${' --- |' * columns.length}');
      for (final token in list) {
        final cells = [
          _cell(token.name),
          _value(token.value),
          for (final theme in themes.values)
            _value(theme[(type, token.name)] ?? token.value),
        ];
        buffer.writeln('| ${cells.join(' | ')} |');
      }
    }
    return buffer.toString();
  }

  static String _value(Object value) =>
      _cell(value is String ? value : jsonEncode(value));

  static String _cell(String text) => text
      .replaceAll('|', r'\|')
      .replaceAll('<', '&lt;')
      .replaceAll(RegExp(r'[\r\n]+'), ' ');
}
