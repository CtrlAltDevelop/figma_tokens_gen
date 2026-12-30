/// Reads the settings of a `figma_tokens_gen.yaml`.
///
/// Only the YAML such a file needs, so as not to add a dependency: top-level
/// `key: value`, and under a key with no value an indented block of either
/// `- item` lines (a list) or `name: value` lines (a map). `[a, b]` is also a
/// list. Quotes and `#` comments work. Each value of the result is a `String`,
/// a `List<String>` or a `Map<String, String>`.
///
/// Anything else throws a [FormatException] rather than being guessed at.
Map<String, Object> parseConfig(String source) {
  final out = <String, Object>{};
  String? block;
  var number = 0;
  Never fail(String why) => throw FormatException('Config line $number: $why');

  String scalar(String text) {
    final value = text.trim();
    if (value.length > 1 &&
        (value.startsWith('"') && value.endsWith('"') ||
            value.startsWith("'") && value.endsWith("'"))) {
      return value.substring(1, value.length - 1);
    }
    if (value.isEmpty ||
        RegExp(
          r'^[\[{&*|>!"'
          "'"
          ']',
        ).hasMatch(value)) {
      fail('unsupported value "$value".');
    }
    return value;
  }

  (String, String) pair(String text) {
    final match = RegExp(r'^([^:]+):(?:\s+(.*))?$').firstMatch(text);
    if (match == null) fail('expected "key: value".');
    return (scalar(match[1]!), (match[2] ?? '').trim());
  }

  for (final raw in source.split('\n')) {
    number++;
    // Trimmed first: `.` does not match the `\r` of a CRLF file.
    final line = raw.trimRight().replaceFirst(_comment, '').trimRight();
    if (line.trim().isEmpty) continue;

    if (line.startsWith(' ')) {
      final key = block ?? fail('unexpected indentation.');
      final text = line.trim();
      final current = out[key];
      if (text.startsWith('- ')) {
        if (current is Map) fail('a list item inside a map.');
        out[key] = [...?current as List<String>?, scalar(text.substring(2))];
      } else {
        if (current is List) fail('a map entry inside a list.');
        final (name, value) = pair(text);
        out[key] = {...?current as Map<String, String>?, name: scalar(value)};
      }
      continue;
    }

    final (key, value) = pair(line);
    if (out.containsKey(key) || key == block) fail('"$key" is given twice.');
    block = null;
    if (value.isEmpty) {
      block = key;
    } else if (value.startsWith('[') && value.endsWith(']')) {
      final inner = value.substring(1, value.length - 1).trim();
      out[key] = [if (inner.isNotEmpty) ...inner.split(',').map(scalar)];
    } else {
      out[key] = scalar(value);
    }
  }
  return out;
}

/// A `#` at the start of a line or after a space, outside quotes.
final RegExp _comment = RegExp(
  r'''(?<=^(?:[^"'#]|"[^"]*"|'[^']*'|(?<=\S)#)*)(?:^|(?<=\s))#.*$''',
);
