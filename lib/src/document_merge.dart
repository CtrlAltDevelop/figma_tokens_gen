/// Reading and combining decoded token documents. Internal to the package.
library;

import 'color_value_parser.dart';

/// Deep-merges [source] into [target], copying every map it takes so the
/// caller's document is never aliased into the result — `TokenParser.parseDocuments`
/// promises not to modify its inputs.
void mergeInto(Map<String, Object?> target, Map<String, Object?> source) {
  for (final entry in source.entries) {
    final existing = target[entry.key];
    final incoming = entry.value;
    if (isGroup(existing) && isGroup(incoming)) {
      mergeInto(asMap(existing)!, asMap(incoming)!);
    } else {
      target[entry.key] = _copy(incoming);
    }
  }
}

/// [base] with a [theme] document laid over it, as a new map that shares
/// every subtree the theme leaves alone; neither input is modified. Unlike
/// a second base file, an override that declares no type keeps the one it
/// overrides.
Map<String, Object?> overlay(
  Map<String, Object?> base,
  Map<String, Object?> theme,
) {
  final out = {...base};
  for (final entry in theme.entries) {
    final existing = out[entry.key];
    final incoming = entry.value;
    out[entry.key] = isGroup(existing) && isGroup(incoming)
        ? overlay(asMap(existing)!, asMap(incoming)!)
        : _withTypeOf(existing, incoming);
  }
  return out;
}

/// [incoming] carrying the type [existing] declares, if it has none of its
/// own.
Object? _withTypeOf(Object? existing, Object? incoming) {
  final type = typeOf(existing);
  if (type == null || typeOf(incoming) != null || isGroup(incoming)) {
    return incoming;
  }
  final map = asMap(incoming);
  final isWrapper =
      map != null && (map.containsKey(r'$value') || map.containsKey('value'));
  return {if (isWrapper) ...map else r'$value': incoming, r'$type': type};
}

Object? _copy(Object? value) {
  final map = asMap(value);
  if (map == null) return value;
  return <String, Object?>{
    for (final entry in map.entries) entry.key: _copy(entry.value),
  };
}

Map<String, Object?>? asMap(Object? value) =>
    value is Map<String, Object?> ? value : null;

/// Whether a node holds child tokens rather than a value of its own.
///
/// A bare colour map (`{"hex": …}`, `{"r": …}`) is a value, not a group,
/// even though it carries neither wrapper key.
bool isGroup(Object? value) {
  final map = asMap(value);
  if (map == null) return false;
  if (map.containsKey(r'$value') || map.containsKey('value')) return false;
  return ColorValueParser.parse(map) == null;
}

/// The type a token node declares for itself, or `null` when it declares
/// none. Only a wrapper can: `$type`, or `type` in the legacy shape.
String? typeOf(Object? node) {
  final map = asMap(node);
  if (map == null) return null;
  if (!map.containsKey(r'$value') && !map.containsKey('value')) return null;
  final type = map[r'$type'] ?? map['type'];
  return type is String ? type : null;
}
