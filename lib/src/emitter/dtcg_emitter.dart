import 'dart:convert';

import '../flat_tokens.dart';
import '../models/color_token.dart';
import 'token_emitter.dart';

/// Re-exports the resolved tokens as nested W3C design-token (DTCG) JSON,
/// whatever shape they were authored in, so another tool — or this one — can
/// read them back.
///
/// Aliases are written as the values they resolve to. Themes are kept under
/// `$extensions.figma_tokens_gen.themes`, each a complete token tree.
class DtcgEmitter implements TokenEmitter {
  /// Creates an emitter writing [fileName].
  const DtcgEmitter({this.fileName = defaultFileName});

  /// The file this emitter writes.
  static const String defaultFileName = 'tokens.tokens.json';

  @override
  final String fileName;

  @override
  String emit(TokenSet tokens) {
    final document = _tree(tokens);
    if (tokens.themes.isNotEmpty) {
      document[r'$extensions'] = {
        'figma_tokens_gen': {
          'themes': {
            for (final theme in tokens.themes.entries)
              theme.key: _tree(theme.value),
          },
        },
      };
    }
    return '${const JsonEncoder.withIndent('  ').convert(document)}\n';
  }

  static Map<String, Object?> _tree(TokenSet tokens) {
    final root = <String, Object?>{};
    for (final token in flattenTokens(tokens)) {
      final path = token.name.split('/');
      var group = root;
      var i = 0;
      for (; i < path.length - 1; i++) {
        final child = group.putIfAbsent(path[i], () => <String, Object?>{});
        // A key holding a `/` can make a token and a group share a path.
        if (child is! Map<String, Object?> || child.containsKey(r'$value')) {
          break;
        }
        group = child;
      }
      var key = path.sublist(i).join('.');
      while (group.containsKey(key)) {
        key = '$key.2';
      }
      group[key] = <String, Object?>{
        r'$type': token.type,
        r'$value': _value(token.type, token.value),
      };
    }
    return root;
  }

  static Object _value(String type, Object value) {
    String px(Object? number) => '${number}px';
    switch (type) {
      case 'dimension':
        return px(value);
      case 'duration':
        return '${value}ms';
      case 'typography':
        return {
          for (final part in (value as Map<String, Object>).entries)
            part.key: part.key == 'fontSize' || part.key == 'letterSpacing'
                ? px(part.value)
                : part.value,
        };
      case 'shadow':
        return [
          for (final l in (value as List).cast<Map<String, Object>>())
            {
              'offsetX': px(l['x']),
              'offsetY': px(l['y']),
              'blur': px(l['blur']),
              'spread': px(l['spread']),
              'color': l['color'],
            },
        ];
      case 'border':
        final border = value as Map<String, Object>;
        return {...border, 'width': px(border['width'])};
      case 'gradient':
        final gradient = value as Map<String, Object>;
        // The standard shape is the bare list of stops; anything it cannot
        // say keeps the map this package also reads.
        return gradient['type'] == 'linear' && gradient['angle'] == 180
            ? gradient['stops']!
            : gradient;
      default:
        return value;
    }
  }
}
