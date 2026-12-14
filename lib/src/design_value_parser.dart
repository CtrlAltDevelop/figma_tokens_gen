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
    if (raw is num) return raw.toDouble();
    if (raw is! String) return null;
    final match = _length.firstMatch(raw.trim());
    if (match == null) return null;
    final number = double.parse(match.group(1)!);
    final unit = match.group(2)?.toLowerCase();
    return (unit == 'rem' || unit == 'em') ? number * _remInPixels : number;
  }

  /// A CSS weight (`700`, `"700"`) or a name (`"Bold"`, `"semi bold"`),
  /// snapped to the nine weights Flutter has. `null` if unreadable.
  static int? fontWeight(Object? raw) {
    final int? weight;
    if (raw is num) {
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
    if (raw is num) return raw.toDouble();
    if (raw is! String) return null;
    final text = raw.trim();
    if (text.endsWith('%')) {
      final percent = double.tryParse(text.substring(0, text.length - 1));
      return percent == null ? null : percent / 100;
    }
    final match = _length.firstMatch(text);
    if (match == null) return null;
    final number = double.parse(match.group(1)!);
    if (match.group(2) == null) return number;
    final pixels = dimension(text)!;
    return (fontSize == null || fontSize == 0) ? null : pixels / fontSize;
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

  /// Absent is `null` (use the default); present but unreadable is NaN.
  static double? _optional(Object? raw, Object? Function(Object?) deref) {
    if (raw == null) return null;
    return dimension(deref(raw)) ?? double.nan;
  }
}
