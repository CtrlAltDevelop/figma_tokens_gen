/// Converts Figma token identifiers into valid Dart identifiers.
///
/// Kept free of any I/O or JSON knowledge so the casing rules can be tested in
/// isolation — they are the part most likely to need tweaking per design team.
abstract final class Naming {
  /// Reserved words that cannot be used bare as Dart member names.
  static const _reservedWords = <String>{
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'covariant',
    'default',
    'deferred',
    'do',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'false',
    'final',
    'finally',
    'for',
    'function',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'null',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'sealed',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'true',
    'try',
    'typedef',
    'var',
    'void',
    'when',
    'while',
    'with',
    'yield',
  };

  /// Splits an arbitrary identifier into its word parts, preserving case.
  ///
  /// `extraLight` → `[extra, Light]`, `gray-600` → `[gray, 600]`,
  /// `BG` → `[BG]`.
  ///
  /// Case is deliberately preserved: design systems use acronym tokens like
  /// `BG` and `USD`, and lowercasing them here would emit `backgroundBg`
  /// instead of the `backgroundBG` the designer named.
  ///
  /// One pass over the code units rather than a chain of regular expressions:
  /// every generated member name goes through here twice, and on a large
  /// export this was most of the generator's running time.
  static List<String> words(String source) {
    final parts = <String>[];
    final part = StringBuffer();

    void flush() {
      if (part.isNotEmpty) {
        parts.add(part.toString());
        part.clear();
      }
    }

    // The previous *source* unit, kept or not: a camel-case boundary is read
    // from the text as authored, so `a&B` is one word, as it always was.
    var previous = 0;
    for (var i = 0; i < source.length; i++) {
      final unit = source.codeUnitAt(i);
      if (_isSeparator(unit)) {
        flush();
      } else {
        if (_isUpper(unit) && _isLowerOrDigit(previous)) flush();
        if (_isLegal(unit)) part.writeCharCode(unit);
      }
      previous = unit;
    }
    flush();

    return List.of(parts, growable: false);
  }

  /// `A`–`Z`.
  static bool _isUpper(int unit) => unit >= 0x41 && unit <= 0x5A;

  /// `a`–`z` or `0`–`9`: the left-hand side of a camel-case boundary.
  static bool _isLowerOrDigit(int unit) =>
      (unit >= 0x61 && unit <= 0x7A) || (unit >= 0x30 && unit <= 0x39);

  /// What a Dart identifier may contain: `A-Z a-z 0-9 _ $`. Anything else is
  /// dropped from the word it sits in rather than splitting it.
  static bool _isLegal(int unit) =>
      _isUpper(unit) ||
      (unit >= 0x61 && unit <= 0x7A) ||
      (unit >= 0x30 && unit <= 0x39) ||
      unit == 0x5F ||
      unit == 0x24;

  /// `-`, `_`, `/`, `.` or whitespace — what separates one word from the next.
  static bool _isSeparator(int unit) {
    switch (unit) {
      case 0x2D: // -
      case 0x5F: // _
      case 0x2F: // /
      case 0x2E: // .
      case 0x20: // space
        return true;
    }
    if (unit >= 0x09 && unit <= 0x0D) return true; // tab … carriage return
    return unit > 0x7F && _unicodeSpaces.contains(unit);
  }

  /// The whitespace beyond ASCII that a pasted token name can carry — a
  /// non-breaking space most often. The same set `RegExp(r'\s')` matches.
  static const Set<int> _unicodeSpaces = {
    0x00A0, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, //
    0x2006, 0x2007, 0x2008, 0x2009, 0x200A, 0x2028, 0x2029, 0x202F, //
    0x205F, 0x3000, 0xFEFF,
  };

  /// `Extra Light` → `extraLight`. Returns an empty string for empty input.
  ///
  /// The result is a valid Dart identifier — see [_sanitise]. For a map key or
  /// any other string label, use [toLowerCamelCaseLabel] instead.
  static String toLowerCamelCase(String source) =>
      _sanitise(toLowerCamelCaseLabel(source));

  /// `Extra Light` → `extraLight`, without the identifier escaping that
  /// [toLowerCamelCase] applies.
  ///
  /// A palette key is a string, not an identifier: `500` is a perfectly good
  /// key, and escaping it to `$500` would both rename the token and — since
  /// the emitted literal is single-quoted — read as string interpolation.
  static String toLowerCamelCaseLabel(String source) {
    final parts = words(source);
    if (parts.isEmpty) return '';
    final buffer = StringBuffer(parts.first.toLowerCase());
    for (final part in parts.skip(1)) {
      buffer.write(_capitalise(part));
    }
    return buffer.toString();
  }

  /// `extraLight` → `ExtraLight`, `BG` → `BG`. Empty input gives an empty
  /// string.
  static String toUpperCamelCase(String source) {
    final parts = words(source);
    if (parts.isEmpty) return '';
    return parts.map(_capitalise).join();
  }

  /// `extraLight` → `extra_light`. Returns an empty string for empty input.
  static String toSnakeCase(String source) =>
      words(source).map((part) => part.toLowerCase()).join('_');

  /// Builds the flat constant name for a token, e.g. (`primary`, `extraLight`)
  /// → `primaryExtraLight`.
  static String memberName(String category, String token) =>
      memberNameOf(toLowerCamelCase(category), token);

  /// [memberName] with the category already converted.
  ///
  /// A category names every token under it, so an emitter converts it once
  /// and calls this per token instead of paying for the same conversion
  /// again on each one.
  static String memberNameOf(String categoryPart, String token) {
    final tokenPart = toUpperCamelCase(token);
    if (tokenPart.isEmpty) return categoryPart;
    if (categoryPart.isEmpty) return toLowerCamelCase(token);
    return _sanitise('$categoryPart$tokenPart');
  }

  /// `0`–`9`.
  static bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

  /// Upper-cases the first letter and leaves the rest untouched, so an
  /// all-caps token such as `BG` survives intact.
  static String _capitalise(String part) =>
      part.isEmpty ? part : part[0].toUpperCase() + part.substring(1);

  /// Guards against output that would not compile: leading digits and
  /// reserved words both produce invalid Dart member names.
  static String _sanitise(String identifier) {
    if (identifier.isEmpty) return identifier;
    final prefixed = _isDigit(identifier.codeUnitAt(0))
        ? r'$' + identifier
        : identifier;
    return _reservedWords.contains(prefixed) ? '${prefixed}_' : prefixed;
  }
}
