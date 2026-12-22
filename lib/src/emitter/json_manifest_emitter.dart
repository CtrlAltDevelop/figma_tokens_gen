import 'dart:convert';

import '../flat_tokens.dart';
import '../models/color_token.dart';
import 'token_emitter.dart';

/// Emits the resolved tokens as JSON, for tools that should not have to
/// understand aliases or export shapes:
///
/// ```json
/// {
///   "tokens": [{"name": "color/primary", "type": "color", "value": "#6750A4"}],
///   "themes": {"dark": [...]}
/// }
/// ```
///
/// Colours are `#RRGGBB` or `#RRGGBBAA`, lengths logical pixels, durations
/// milliseconds. Each theme lists its complete set.
class JsonManifestEmitter implements TokenEmitter {
  const JsonManifestEmitter({this.fileName = defaultFileName});

  static const String defaultFileName = 'tokens.json';

  @override
  final String fileName;

  @override
  String emit(TokenSet tokens) {
    final manifest = {
      'tokens': _list(tokens),
      if (tokens.themes.isNotEmpty)
        'themes': {
          for (final theme in tokens.themes.entries)
            theme.key: _list(theme.value),
        },
    };
    return '${const JsonEncoder.withIndent('  ').convert(manifest)}\n';
  }

  static List<Map<String, Object>> _list(TokenSet tokens) => [
        for (final t in flattenTokens(tokens))
          {'name': t.name, 'type': t.type, 'value': t.value},
      ];
}
