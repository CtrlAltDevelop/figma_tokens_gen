import 'dart:convert';

import 'color_modifier.dart';
import 'color_value_parser.dart';
import 'design_value_parser.dart';
import 'document_merge.dart';
import 'math_expression.dart';
import 'models/color_token.dart';
import 'models/design_tokens.dart';

/// Thrown when a token file cannot be understood.
class TokenParseException implements Exception {
  const TokenParseException(this.message, {this.source});

  final String message;

  /// The file or document the failure came from, when known.
  final String? source;

  @override
  String toString() =>
      'TokenParseException: $message${source == null ? '' : ' (in $source)'}';
}

/// Turns raw Figma token JSON into a [TokenSet].
///
/// Deliberately has no knowledge of the filesystem so it can be unit-tested
/// against string fixtures and reused by callers that fetch tokens over HTTP.
///
/// Handles the two structures real exports use beyond a flat
/// category/token pair:
///
/// - **Nested groups**, to any depth. Figma's native Variables export writes
///   `color/brand/primary` as three levels of object; the leading key is the
///   category and the rest becomes the token name, so the member is
///   `colorBrandPrimary`.
/// - **Aliases**, the `{group.token}` references a semantic layer uses to
///   point at a primitive one. They resolve against every document passed to
///   [parseDocuments] together, so the primitive may live in another file.
///
/// A token that declares a type other than `color` — `$type` in the DTCG
/// shape, `type` in the legacy one, either set on the token or inherited from
/// a group — is not a colour and is left out. That matters because a bare hex
/// string is accepted without its `#`, so an untyped-looking `"700"` (a font
/// weight) or `"128"` (a spacing) would otherwise parse as a colour.
class TokenParser {
  const TokenParser({
    this.ignoredKeys = defaultIgnoredKeys,
    this.resolveAliases = true,
    this.applyColorModifiers = false,
  });

  /// Whether Tokens Studio colour modifiers (`lighten`, `darken`, `mix`,
  /// `alpha` under `$extensions.studio.tokens.modify`) are applied. Off by
  /// default, which emits the unmodified colour. A modifier that cannot be
  /// applied skips the token and reports it.
  final bool applyColorModifiers;

  /// Top-level keys that carry plugin metadata rather than design tokens.
  static const Set<String> defaultIgnoredKeys = {
    r'$extensions',
    r'$themes',
    r'$metadata',
    r'$description',
    r'$type',
  };

  /// How many aliases may be followed before a chain is treated as broken.
  ///
  /// A cycle is caught outright; this only bounds pathological depth.
  static const int maxAliasHops = 32;

  final Set<String> ignoredKeys;

  /// Whether `{group.token}` values are followed to the token they name.
  ///
  /// Turn it off to treat a reference as an ordinary unparseable value, which
  /// is what versions before 1.1.0 did.
  final bool resolveAliases;

  static final RegExp _reference = RegExp(r'^\{([^{}]+)\}$');
  static final RegExp _referenceSeparator = RegExp(r'[./]');

  /// Parses a single JSON document.
  TokenSet parseJson(String json, {String? source}) =>
      parseDocuments([documentOf(json, source: source)]);

  /// Parses an already-decoded token document.
  TokenSet parseMap(Map<String, Object?> document) =>
      parseDocuments([document]);

  /// Parses [base] as the default theme and, for each entry of [themes], a
  /// variant: [base] with that theme's documents merged over it, then
  /// resolved. A theme therefore only has to state what differs, and an alias
  /// in it can point at any token of the base.
  TokenSet parseThemes(
    List<Map<String, Object?>> base,
    Map<String, List<Map<String, Object?>>> themes,
  ) {
    // Merged once; every theme is laid over this without copying it again.
    final merged = <String, Object?>{};
    for (final document in base) {
      mergeInto(merged, document);
    }
    return _resolve(merged).withThemes({
      for (final entry in themes.entries)
        entry.key: _resolve(entry.value.fold(merged, overlay)),
    });
  }

  /// Decodes one document without interpreting it, for callers that want to
  /// hand several to [parseDocuments] at once.
  Map<String, Object?> documentOf(String json, {String? source}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException catch (e) {
      throw TokenParseException('Invalid JSON: ${e.message}', source: source);
    }
    if (decoded is! Map<String, Object?>) {
      throw TokenParseException(
        'Expected a JSON object at the root, got ${decoded.runtimeType}',
        source: source,
      );
    }
    return decoded;
  }

  /// Parses several documents as one token set.
  ///
  /// Documents are deep-merged in iteration order — groups combine, and a
  /// token declared twice is taken from the last document that declares it —
  /// and only then resolved, so an alias can point at a token defined in an
  /// earlier or later file. Prefer this over [merge] for that reason; [merge]
  /// resolves each document on its own and cannot see across files.
  ///
  /// The inputs are not modified.
  TokenSet parseDocuments(Iterable<Map<String, Object?>> documents) {
    // One document has nothing to merge with, so it needs no defensive copy
    // either: resolving only reads. That is the common case — a single file,
    // or a whole export handed over as one map — and the copy is the most
    // expensive thing the parser does on a large token set.
    final list = documents is List<Map<String, Object?>>
        ? documents
        : documents.toList(growable: false);
    if (list.length == 1) return _resolve(list.first);

    final merged = <String, Object?>{};
    for (final document in list) {
      mergeInto(merged, document);
    }
    return _resolve(merged);
  }

  /// Merges several parsed documents, later categories extending earlier ones
  /// of the same name. Token order is preserved; a repeated token name wins
  /// from the last document that declares it.
  TokenSet merge(Iterable<List<TokenCategory>> documents) {
    final byName = <String, Map<String, ColorToken>>{};
    for (final categories in documents) {
      for (final category in categories) {
        final bucket = byName.putIfAbsent(category.name, () => {});
        for (final token in category.tokens) {
          bucket[token.name] = token;
        }
      }
    }
    return TokenSet([
      for (final entry in byName.entries)
        TokenCategory(
          name: entry.key,
          tokens: entry.value.values.toList(growable: false),
        ),
    ]);
  }

  /// Exposed so callers can merge across files without re-encoding to JSON.
  ///
  /// Aliases resolve only within this one document; use [parseDocuments] when
  /// the target may be in another file.
  List<TokenCategory> categoriesOf(String json, {String? source}) =>
      parseJson(json, source: source).categories;

  // --- structure -----------------------------------------------------------

  TokenSet _resolve(Map<String, Object?> document) {
    final sink = _Sink();
    final categories = <TokenCategory>[];

    for (final entry in document.entries) {
      if (ignoredKeys.contains(entry.key)) continue;
      final value = entry.value;
      if (value is String) {
        // A bare colour at the root is a token too; anything else — a title,
        // a version string — is not worth a warning.
        if (_looksLikeColour(value)) sink.rootToken(entry.key);
        continue;
      }
      if (value is! Map<String, Object?>) continue;

      if (!isGroup(value)) {
        // A token at the root has no category to prefix its name with, which
        // is the one shape this generator cannot name. Say so rather than
        // dropping it silently.
        sink.rootToken(entry.key);
        continue;
      }

      final tokens = <ColorToken>[];
      _collect(
        group: value,
        path: const [],
        root: document,
        inheritedType: _groupType(document),
        category: entry.key,
        out: tokens,
        sink: sink,
      );
      if (tokens.isNotEmpty) {
        categories.add(
          TokenCategory(
            name: entry.key,
            tokens: tokens.toList(growable: false),
          ),
        );
      }
    }

    return TokenSet(
      categories.toList(growable: false),
      warnings: sink.issues.map((i) => i.message).toList(growable: false),
      spacings: sink.spacings,
      shadows: sink.shadows,
      typographies: sink.typographies,
      gradients: sink.gradients,
      borders: sink.borders,
      durations: sink.durations,
      easings: sink.easings,
      opacities: sink.opacities,
      issues: sink.issues,
    );
  }

  /// Whether a root-level string is plainly meant as a colour: a `#` hex or an
  /// alias. A bare `100` could as well be a version number, so it is not.
  bool _looksLikeColour(String value) {
    final trimmed = value.trim();
    return trimmed.startsWith('#')
        ? ColorValueParser.parse(trimmed) != null
        : _referenceOf(trimmed) != null;
  }

  /// Walks one category, descending through nested groups and appending a
  /// [ColorToken] for every leaf that resolves to a colour.
  ///
  /// [inheritedType] is the `$type` declared by the nearest enclosing group.
  void _collect({
    required Map<String, Object?> group,
    required List<String> path,
    required Map<String, Object?> root,
    required String? inheritedType,
    required String category,
    required List<ColorToken> out,
    required _Sink sink,
  }) {
    final groupType = _groupType(group) ?? inheritedType;
    for (final entry in group.entries) {
      if (ignoredKeys.contains(entry.key)) continue;
      final childPath = [...path, entry.key];

      if (isGroup(entry.value)) {
        _collect(
          group: asMap(entry.value)!,
          path: childPath,
          root: root,
          inheritedType: groupType,
          category: category,
          out: out,
          sink: sink,
        );
        continue;
      }

      final name = childPath.join('/');
      final label = '$category/$name';
      if (_collectOther(
        entry.value,
        inheritedType: groupType,
        root: root,
        label: label,
        sink: sink,
      )) {
        continue;
      }
      final argb = _valueOf(
        entry.value,
        inheritedType: groupType,
        root: root,
        label: label,
        sink: sink,
      );
      if (argb != null) out.add(ColorToken(name: name, argb: argb));
    }
  }

  // --- values --------------------------------------------------------------

  /// Resolves one token entry to a colour, following any alias chain.
  ///
  /// Accepts the three shapes seen in real exports: a DTCG wrapper
  /// (`{"$value": …}`), the legacy wrapper (`{"value": …}`), and a bare value
  /// (`"#RRGGBB"` or an rgb map). Returns `null` for anything that is not a
  /// colour — a spacing token, a broken alias — and records a warning in the
  /// cases a design team would want to know about.
  ///
  /// [inheritedType] is the `$type` the entry's group declares. The type of
  /// every token along an alias chain is checked, so an alias to a font weight
  /// is no more a colour than the font weight itself.
  int? _valueOf(
    Object? entry, {
    required String? inheritedType,
    required Map<String, Object?> root,
    required String label,
    required _Sink sink,
  }) {
    var node = entry;
    var inherited = inheritedType;
    final visited = <String>{};
    final modifiers = <Map<String, Object?>>[];

    for (var hop = 0; hop <= maxAliasHops; hop++) {
      final type = typeOf(node) ?? inherited;
      if (!_isColourType(type)) return null;
      final modifier = applyColorModifiers ? modifierOf(node) : null;
      if (modifier != null) modifiers.add(modifier);

      final raw = _unwrap(node);
      final reference = _referenceOf(raw);
      if (reference == null) {
        final argb = ColorValueParser.parse(raw);
        // An untyped value that is not a colour is probably not meant as one;
        // a token that says it is `color` and cannot be read is a mistake
        // worth surfacing, not a silent hole in the generated file.
        if (argb == null && type != null) {
          sink.issue(
            TokenIssueKind.invalidValue,
            label,
            'Token "$label" is declared a colour, but its value could not '
            'be read as one. It was skipped.',
          );
        }
        if (argb == null) return null;
        return _modified(argb, modifiers, root: root, label: label, sink: sink);
      }

      if (!visited.add(reference)) {
        sink.issue(
          TokenIssueKind.aliasCycle,
          label,
          'Token "$label" is part of an alias cycle through '
          '"{$reference}" and was skipped.',
        );
        return null;
      }

      final found = _lookup(root, reference);
      final target = found?.node;
      if (target == null) {
        sink.issue(
          TokenIssueKind.unresolvedReference,
          label,
          'Token "$label" references "{$reference}", which no token defines. '
          'It was skipped.',
        );
        return null;
      }
      if (isGroup(target)) {
        sink.issue(
          TokenIssueKind.referenceToGroup,
          label,
          'Token "$label" references "{$reference}", which is a group of '
          'tokens rather than a single token. It was skipped.',
        );
        return null;
      }
      node = target;
      inherited = found!.inheritedType;
    }

    sink.issue(
      TokenIssueKind.aliasTooDeep,
      label,
      'Token "$label" was skipped: its alias chain is longer than '
      '$maxAliasHops references.',
    );
    return null;
  }

  /// [argb] with [modifiers] applied, the one nearest the value first.
  int? _modified(
    int argb,
    List<Map<String, Object?>> modifiers, {
    required Map<String, Object?> root,
    required String label,
    required _Sink sink,
  }) {
    Object? deref(Object? value) => _follow(
          value,
          inheritedType: null,
          root: root,
          label: label,
          sink: sink,
        )?.raw;

    var result = argb;
    for (final modifier in modifiers.reversed) {
      final raw = deref(modifier['value']);
      final amount =
          raw is num ? raw.toDouble() : double.tryParse('$raw'.trim());
      final next = amount == null || !amount.isFinite
          ? null
          : modifyColor(
              result,
              type: '${modifier['type']}',
              amount: amount,
              space: '${modifier['space'] ?? 'srgb'}',
              other: ColorValueParser.parse(deref(modifier['color'])),
            );
      if (next == null) {
        sink.issue(
          TokenIssueKind.invalidValue,
          label,
          'Token "$label" has a colour modifier that could not be applied '
          '(${modifier['type']} in ${modifier['space'] ?? 'srgb'}). '
          'It was skipped.',
        );
        return null;
      }
      result = next;
    }
    return result;
  }

  // --- expressions ----------------------------------------------------------

  static final RegExp _operator = RegExp(r'[-+*/({]');

  /// [raw] worked out if it is an arithmetic expression, unchanged if it is a
  /// plain value, and `null` if it names something that is not a number.
  double? _dimensionOf(
    Object? raw, {
    required Map<String, Object?> root,
    required String label,
    required _Sink sink,
    Set<String> visiting = const {},
  }) {
    final plain = DesignValueParser.dimension(raw);
    if (plain != null || raw is! String || !raw.contains(_operator)) {
      return plain;
    }
    return evaluateExpression(raw, (term) {
      final reference = _referenceOf(term);
      if (reference == null) return DesignValueParser.dimension(term);
      // Without this, `b = {a} + {a}`, `c = {b} + {b}`… doubles every step.
      final known = sink.dimensions[reference];
      if (known != null) return known;
      if (visiting.contains(reference) || visiting.length >= maxAliasHops) {
        return null;
      }
      final found = _follow(
        term,
        inheritedType: null,
        root: root,
        label: label,
        sink: sink,
      );
      final value = _dimensionOf(
        found?.raw,
        root: root,
        label: label,
        sink: sink,
        visiting: {...visiting, reference},
      );
      if (value != null) sink.dimensions[reference] = value;
      return value;
    });
  }

  // --- spacing, typography and shadow ---------------------------------------

  static const Set<String> _spacingTypes = {
    'dimension',
    'spacing',
    'sizing',
    'borderradius',
    'radius',
  };
  static const Set<String> _shadowTypes = {'shadow', 'boxshadow'};
  static const Set<String> _easingTypes = {'cubicbezier', 'easing'};
  static const Set<String> _borderTypes = {'border', 'stroke'};
  static const Map<String, GradientKind> _gradientTypes = {
    'gradient': GradientKind.linear,
    'lineargradient': GradientKind.linear,
    'radialgradient': GradientKind.radial,
    'sweepgradient': GradientKind.sweep,
  };

  /// Handles a token whose type is not colour, if it is one of the kinds
  /// this parser reads. Returns whether it took the token.
  bool _collectOther(
    Object? entry, {
    required String? inheritedType,
    required Map<String, Object?> root,
    required String label,
    required _Sink sink,
  }) {
    var type = typeOf(entry) ?? inheritedType;
    // An alias with no type of its own takes the type of what it names.
    if (type == null && _referenceOf(_unwrap(entry)) != null) {
      type = _follow(
        entry,
        inheritedType: inheritedType,
        root: root,
        label: label,
        sink: null,
      )?.type;
    }
    final kind = type?.trim().toLowerCase();
    final isSpacing = _spacingTypes.contains(kind);
    final isShadow = _shadowTypes.contains(kind);
    final isGradient = _gradientTypes.containsKey(kind);
    final isBorder = _borderTypes.contains(kind);
    final isDuration = kind == 'duration';
    final isOpacity = kind == 'opacity';
    final isEasing = _easingTypes.contains(kind);
    final isTypography = kind == 'typography';
    final known = isSpacing ||
        isShadow ||
        isTypography ||
        isGradient ||
        isBorder ||
        isDuration ||
        isEasing ||
        isOpacity;
    if (!known) return false;

    final found = _follow(
      entry,
      inheritedType: inheritedType,
      root: root,
      label: label,
      sink: sink,
    );
    if (found == null) return true;

    // A field of a composite may be an expression too; a plain value, or a
    // string that is not arithmetic (a font name), is left as it is.
    Object? deref(Object? value) {
      final raw = _follow(
        value,
        inheritedType: null,
        root: root,
        label: label,
        sink: sink,
      )?.raw;
      if (raw is! String ||
          !raw.contains(_operator) ||
          DesignValueParser.dimension(raw) != null) {
        return raw;
      }
      return _dimensionOf(raw, root: root, label: label, sink: sink) ?? raw;
    }

    if (isSpacing) {
      final value = _dimensionOf(
        found.raw,
        root: root,
        label: label,
        sink: sink,
      );
      if (value != null) {
        sink.spacings.add(SpacingToken(name: label, value: value));
        return true;
      }
    } else if (isOpacity) {
      final value = DesignValueParser.opacity(found.raw);
      if (value != null) {
        sink.opacities.add(OpacityToken(name: label, value: value));
        return true;
      }
    } else if (isDuration) {
      final micros = DesignValueParser.duration(found.raw);
      if (micros != null) {
        sink.durations.add(DurationToken(name: label, microseconds: micros));
        return true;
      }
    } else if (isEasing) {
      final p = DesignValueParser.easing(found.raw, deref);
      if (p != null) {
        sink.easings.add(
          EasingToken(name: label, x1: p[0], y1: p[1], x2: p[2], y2: p[3]),
        );
        return true;
      }
    } else if (isBorder) {
      final border = DesignValueParser.border(found.raw, label, deref);
      if (border != null) {
        sink.borders.add(border);
        return true;
      }
    } else if (isGradient) {
      final gradient = DesignValueParser.gradient(
        found.raw,
        deref,
        kind: _gradientTypes[kind]!,
      );
      if (gradient != null) {
        sink.gradients.add(
          GradientToken(
            name: label,
            kind: gradient.kind,
            angle: gradient.angle,
            stops: gradient.stops,
          ),
        );
        return true;
      }
    } else if (isShadow) {
      final layers = DesignValueParser.shadow(found.raw, deref);
      if (layers != null) {
        sink.shadows.add(ShadowToken(name: label, layers: layers));
        return true;
      }
    } else {
      final token = DesignValueParser.typography(found.raw, label, deref);
      if (token != null) {
        sink.typographies.add(token);
        return true;
      }
    }
    sink.issue(
      TokenIssueKind.invalidValue,
      label,
      'Token "$label" is declared $kind, but its value could not be read '
      'as one. It was skipped.',
    );
    return true;
  }

  /// Follows the alias chain from [entry] to the token that holds a value.
  ///
  /// With a [sink], a broken chain is reported; without one, it only returns
  /// `null`, for callers that are asking "what type is this?" and will ask
  /// again, loudly, if they care.
  ({Object? raw, String? type})? _follow(
    Object? entry, {
    required String? inheritedType,
    required Map<String, Object?> root,
    required String label,
    required _Sink? sink,
  }) {
    var node = entry;
    var inherited = inheritedType;
    final visited = <String>{};
    for (var hop = 0; hop <= maxAliasHops; hop++) {
      final type = typeOf(node) ?? inherited;
      final raw = _unwrap(node);
      final reference = _referenceOf(raw);
      if (reference == null) return (raw: raw, type: type);

      if (!visited.add(reference)) {
        sink?.issue(
          TokenIssueKind.aliasCycle,
          label,
          'Token "$label" is part of an alias cycle through '
          '"{$reference}" and was skipped.',
        );
        return null;
      }
      final found = _lookup(root, reference);
      final target = found?.node;
      if (target == null) {
        sink?.issue(
          TokenIssueKind.unresolvedReference,
          label,
          'Token "$label" references "{$reference}", which no token defines. '
          'It was skipped.',
        );
        return null;
      }
      if (isGroup(target)) {
        sink?.issue(
          TokenIssueKind.referenceToGroup,
          label,
          'Token "$label" references "{$reference}", which is a group of '
          'tokens rather than a single token. It was skipped.',
        );
        return null;
      }
      node = target;
      inherited = found!.inheritedType;
    }
    sink?.issue(
      TokenIssueKind.aliasTooDeep,
      label,
      'Token "$label" was skipped: its alias chain is longer than '
      '$maxAliasHops references.',
    );
    return null;
  }

  /// Strips the DTCG or legacy wrapper from a token node, if it has one.
  static Object? _unwrap(Object? node) {
    final map = asMap(node);
    if (map == null) return node;
    if (map.containsKey(r'$value')) return map[r'$value'];
    if (map.containsKey('value')) return map['value'];
    return node;
  }

  /// The `$type` a group declares for the tokens below it, if any.
  static String? _groupType(Map<String, Object?> group) {
    final type = group[r'$type'];
    return type is String ? type : null;
  }

  /// An undeclared type is given the benefit of the doubt: plenty of exports
  /// never write one, and their values are colours.
  static bool _isColourType(String? type) =>
      type == null || type.trim().toLowerCase() == 'color';

  /// The path inside a `{group.token}` reference, or `null` if [raw] is not
  /// one.
  String? _referenceOf(Object? raw) {
    if (!resolveAliases || raw is! String) return null;
    final match = _reference.firstMatch(raw.trim());
    final path = match?.group(1)?.trim();
    return (path == null || path.isEmpty) ? null : path;
  }

  /// Walks [reference] — dot- or slash-separated — down from the document
  /// root. Returns the node it names along with the `$type` its enclosing
  /// groups declare, or `null` if the path does not exist.
  ///
  /// A name may itself contain a dot (`space.0.5`), so when the shortest
  /// segment leads nowhere, longer ones are tried.
  static ({Object? node, String? inheritedType})? _lookup(
    Map<String, Object?> node,
    String reference, [
    String? inheritedType,
  ]) {
    final type = _groupType(node) ?? inheritedType;
    for (final separator in _referenceSeparator.allMatches(reference)) {
      final child = asMap(node[reference.substring(0, separator.start)]);
      if (child == null) continue;
      final found = _lookup(child, reference.substring(separator.end), type);
      if (found != null) return found;
    }
    if (!node.containsKey(reference)) return null;
    return (node: node[reference], inheritedType: type);
  }
}

/// What one parse collects besides colours: the other token kinds and every
/// reason a token was skipped.
class _Sink {
  final spacings = <SpacingToken>[];
  final shadows = <ShadowToken>[];
  final typographies = <TypographyToken>[];
  final gradients = <GradientToken>[];
  final borders = <BorderToken>[];
  final durations = <DurationToken>[];
  final easings = <EasingToken>[];
  final opacities = <OpacityToken>[];
  final issues = <TokenIssue>[];

  /// Referenced dimensions already worked out.
  final dimensions = <String, double>{};

  void issue(TokenIssueKind kind, String token, String message) =>
      issues.add(TokenIssue(kind: kind, token: token, message: message));

  void rootToken(String key) => issue(
        TokenIssueKind.rootToken,
        key,
        'Token "$key" sits at the root of the document, outside any category, '
        'and was skipped.',
      );
}
