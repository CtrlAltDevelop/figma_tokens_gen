import 'color_value_parser.dart';
import 'models/design_tokens.dart';

/// Reads the values of the non-colour token types: dimensions, font weights,
/// line heights and shadow layers. Pure functions over decoded JSON; alias
/// resolution is the parser's business, not this class's.
abstract final class DesignValueParser {
  /// A CSS pixel is a Flutter logical pixel; `rem` and `em` use the browser's
  /// default 16.
  static const double _remInPixels = 16;

  static final RegExp _length = RegExp(
    r'^(-?(?:\d+\.?\d*|\.\d+))\s*(px|rem|em)?$',
    caseSensitive: false,
  );

  static const Map<String, int> _weightNames = {
    'thin': 100,
    'hairline': 100,
    'extralight': 200,
    'ultralight': 200,
    'light': 300,
    'regular': 400,
    'normal': 400,
    'medium': 500,
    'semibold': 600,
    'demibold': 600,
    'bold': 700,
    'extrabold': 800,
    'ultrabold': 800,
    'black': 900,
    'heavy': 900,
  };

  /// A number, or a string like `4px`, `1.5rem`, `12`. `null` otherwise.
  static double? dimension(Object? raw) {
    if (raw is num) return _finite(raw.toDouble());
    if (raw is! String) return null;
    final match = _length.firstMatch(raw.trim());
    if (match == null) return null;
    final number = double.parse(match.group(1)!);
    final unit = match.group(2)?.toLowerCase();
    return _finite(
      (unit == 'rem' || unit == 'em') ? number * _remInPixels : number,
    );
  }

  /// A CSS weight (`700`, `"700"`) or a name (`"Bold"`, `"semi bold"`),
  /// snapped to the nine weights Flutter has. `null` if unreadable.
  static int? fontWeight(Object? raw) {
    final int? weight;
    if (raw is num && raw.isFinite) {
      weight = raw.round();
    } else if (raw is String) {
      final key = raw.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
      weight = _weightNames[key] ?? int.tryParse(key);
    } else {
      return null;
    }
    if (weight == null || weight < 1 || weight > 1000) return null;
    return ((weight / 100).round().clamp(1, 9)) * 100;
  }

  /// A line height as a multiple of the font size: `1.5`, `"150%"`, or, given
  /// the [fontSize] it divides, `"24px"`.
  static double? lineHeight(Object? raw, {double? fontSize}) {
    if (raw is num) return _finite(raw.toDouble());
    if (raw is! String) return null;
    final text = raw.trim();
    if (text.endsWith('%')) {
      final percent = double.tryParse(text.substring(0, text.length - 1));
      return percent == null ? null : _finite(percent / 100);
    }
    final match = _length.firstMatch(text);
    if (match == null) return null;
    final number = double.parse(match.group(1)!);
    if (match.group(2) == null) return _finite(number);
    final pixels = dimension(text);
    return (pixels == null || fontSize == null || fontSize == 0)
        ? null
        : _finite(pixels / fontSize);
  }

  /// A text style from a map of its parts, or `null` if it has none or one is
  /// unreadable.
  static TypographyToken? typography(
    Object? raw,
    String label,
    Object? Function(Object?) deref,
  ) {
    if (raw is! Map<String, Object?>) return null;
    Object? field(String key) => raw.containsKey(key) ? deref(raw[key]) : null;

    final family = field('fontFamily');
    final fontSize = field('fontSize');
    final weight = field('fontWeight');
    final lineHeight = field('lineHeight');
    final spacing = field('letterSpacing');
    final size = dimension(fontSize);
    final height = DesignValueParser.lineHeight(lineHeight, fontSize: size);
    final letters = dimension(spacing);
    final familyName = family is List ? family.firstOrNull : family;

    // A part that is present but unreadable fails the style: a style with its
    // size silently missing would render at the default size.
    if ((fontSize != null && size == null) ||
        (weight != null && fontWeight(weight) == null) ||
        (lineHeight != null && height == null) ||
        (spacing != null && letters == null) ||
        (familyName != null && familyName is! String)) {
      return null;
    }
    final parts = [family, fontSize, weight, lineHeight, spacing];
    if (parts.every((part) => part == null)) return null;
    return TypographyToken(
      name: label,
      fontFamily: familyName as String?,
      fontSize: size,
      fontWeight: fontWeight(weight),
      lineHeight: height,
      letterSpacing: letters,
    );
  }

  /// A shadow value: one layer map, or a list of them. Each layer takes
  /// `x`/`offsetX`, `y`/`offsetY`, `blur`, `spread` and `color`; a layer
  /// without a readable colour, or with an unreadable number, fails the whole
  /// token. [deref] resolves an alias found inside a field.
  static List<ShadowLayer>? shadow(
    Object? raw,
    Object? Function(Object?) deref,
  ) {
    final layers = raw is List ? raw : [raw];
    if (layers.isEmpty) return null;
    final out = <ShadowLayer>[];
    for (final layer in layers) {
      if (layer is! Map<String, Object?>) return null;
      final color = ColorValueParser.parse(deref(layer['color']));
      final dx = _optional(layer['x'] ?? layer['offsetX'], deref);
      final dy = _optional(layer['y'] ?? layer['offsetY'], deref);
      final blur = _optional(layer['blur'], deref);
      final spread = _optional(layer['spread'], deref);
      if (color == null ||
          [dx, dy, blur, spread].any((v) => v != null && v.isNaN)) {
        return null;
      }
      out.add(
        ShadowLayer(
          argb: color,
          dx: dx ?? 0,
          dy: dy ?? 0,
          blur: blur ?? 0,
          spread: spread ?? 0,
        ),
      );
    }
    return out;
  }

  /// A gradient value: a list of stops, or a map with `stops` and an optional
  /// `angle` (degrees, `90` or `"90deg"`; default 180). A stop is a map with a
  /// `color` and an optional `position` (0 to 1, or `"50%"`); with no
  /// positions the stops are spread evenly. Fewer than two stops, or any
  /// unreadable part, is `null`.
  ///
  /// The map's `type` (`linear`, `radial`, `sweep`, `angular` or `conic`)
  /// overrides [kind], which comes from the token's declared type.
  static ({double angle, GradientKind kind, List<GradientStop> stops})?
      gradient(
    Object? raw,
    Object? Function(Object?) deref, {
    GradientKind kind = GradientKind.linear,
  }) {
    final map = raw is Map<String, Object?> ? raw : null;
    final list = raw is List ? raw : map?['stops'];
    if (list is! List || list.length < 2) return null;

    var shape = kind;
    if (map != null && map['type'] != null) {
      final named =
          _gradientKinds['${deref(map['type'])}'.trim().toLowerCase()];
      if (named == null) return null;
      shape = named;
    }

    var angle = shape == GradientKind.linear ? 180.0 : 0.0;
    if (map != null && map['angle'] != null) {
      final text = '${deref(map['angle'])}'.trim().replaceAll(
            RegExp('deg\$', caseSensitive: false),
            '',
          );
      final parsed = double.tryParse(text);
      if (parsed == null || !parsed.isFinite) return null;
      angle = parsed;
    }

    final colors = <int>[];
    final positions = <double?>[];
    for (final stop in list) {
      if (stop is! Map<String, Object?>) return null;
      final color = ColorValueParser.parse(deref(stop['color']));
      final position = _position(deref(stop['position']));
      if (color == null || (stop['position'] != null && position == null)) {
        return null;
      }
      colors.add(color);
      positions.add(position);
    }
    final spread = positions.every((p) => p == null);
    if (!spread && positions.any((p) => p == null)) return null;
    return (
      angle: angle,
      kind: shape,
      stops: [
        for (var i = 0; i < colors.length; i++)
          GradientStop(
            argb: colors[i],
            position: spread ? i / (colors.length - 1) : positions[i]!,
          ),
      ],
    );
  }

  static const Map<String, GradientKind> _gradientKinds = {
    'linear': GradientKind.linear,
    'radial': GradientKind.radial,
    'sweep': GradientKind.sweep,
    'angular': GradientKind.sweep,
    'conic': GradientKind.sweep,
  };

  static final RegExp _time = RegExp(
    r'^(-?(?:\d+\.?\d*|\.\d+))\s*(ms|s)?$',
    caseSensitive: false,
  );

  /// A duration in microseconds: `"150ms"`, `"0.5s"`, or a bare number of
  /// milliseconds. `null` if unreadable or negative.
  static int? duration(Object? raw) {
    final match = raw is num
        ? _time.firstMatch('$raw')
        : (raw is String ? _time.firstMatch(raw.trim()) : null);
    if (match == null) return null;
    final number = double.parse(match.group(1)!);
    if (number < 0 || !(number * 1000000).isFinite) return null;
    final seconds = match.group(2)?.toLowerCase() == 's';
    return (number * (seconds ? 1000000 : 1000)).round();
  }

  /// A cubic Bezier: four numbers, `[x1, y1, x2, y2]`, with both x in 0..1.
  /// [deref] resolves an alias found in a coordinate.
  static List<double>? easing(Object? raw, Object? Function(Object?) deref) {
    if (raw is! List || raw.length != 4) return null;
    final points = [for (final v in raw) deref(v)];
    if (points.any((v) => v is! num || !v.isFinite)) return null;
    final n = [for (final v in points) (v as num).toDouble()];
    if (n[0] < 0 || n[0] > 1 || n[2] < 0 || n[2] > 1) return null;
    return n;
  }

  /// An opacity: a number 0 to 1, or a percentage (`"38%"`) 0 to 100.
  /// `null` if unreadable or out of range.
  static double? opacity(Object? raw) {
    final double? value;
    if (raw is num) {
      value = raw.toDouble();
    } else if (raw is String && raw.trim().endsWith('%')) {
      final text = raw.trim();
      final percent = double.tryParse(text.substring(0, text.length - 1));
      value = percent == null ? null : percent / 100;
    } else if (raw is String) {
      value = double.tryParse(raw.trim());
    } else {
      return null;
    }
    if (value == null || !value.isFinite || value < 0 || value > 1) {
      return null;
    }
    // Percentages divide into binary noise: 8 / 100 is not 0.08 exactly.
    return double.parse(value.toStringAsFixed(6));
  }

  static const Set<String> _borderStyles = {
    'solid',
    'dashed',
    'dotted',
    'none',
  };

  /// A border value: a map with a `color`, and an optional `width` (default
  /// 1) and `style` (`solid`, `dashed`, `dotted` or `none`). `null` when the
  /// colour is missing or any part is unreadable.
  static BorderToken? border(
    Object? raw,
    String name,
    Object? Function(Object?) deref,
  ) {
    if (raw is! Map<String, Object?>) return null;
    final color = ColorValueParser.parse(deref(raw['color']));
    final width = raw['width'] == null ? 1.0 : dimension(deref(raw['width']));
    final style = raw['style'] == null
        ? 'solid'
        : '${deref(raw['style'])}'.trim().toLowerCase();
    if (color == null || width == null || !_borderStyles.contains(style)) {
      return null;
    }
    return BorderToken(
      name: name,
      argb: color,
      width: width,
      isVisible: style != 'none',
    );
  }

  /// NaN and the infinities have no literal a generated file could hold.
  static double? _finite(double? value) =>
      value != null && value.isFinite ? value : null;

  /// `0.5`, `"0.5"` or `"50%"` as 0.5; `null` when absent or unreadable.
  static double? _position(Object? raw) {
    if (raw is num) return _finite(raw.toDouble());
    if (raw is! String) return null;
    final text = raw.trim();
    if (text.endsWith('%')) {
      final percent = double.tryParse(text.substring(0, text.length - 1));
      return percent == null ? null : _finite(percent / 100);
    }
    return _finite(double.tryParse(text));
  }

  /// Absent is `null` (use the default); present but unreadable is NaN.
  static double? _optional(Object? raw, Object? Function(Object?) deref) {
    if (raw == null) return null;
    return dimension(deref(raw)) ?? double.nan;
  }
}
