import 'dart:math' as math;

import 'models/color_token.dart';
import 'naming.dart';

/// The WCAG 2 contrast ratio, 1 to 21, of [foreground] on [background]. A
/// translucent background is laid over white, then the foreground over that.
double contrastRatio(int foreground, int background) {
  final back = _over(background, 0xFFFFFFFF);
  final a = _luminance(_over(foreground, back));
  final b = _luminance(back);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

int _over(int top, int bottom) {
  final alpha = ((top >> 24) & 0xFF) / 255;
  int channel(int shift) =>
      (((top >> shift) & 0xFF) * alpha +
              ((bottom >> shift) & 0xFF) * (1 - alpha))
          .round();
  return 0xFF000000 | (channel(16) << 16) | (channel(8) << 8) | channel(0);
}

double _luminance(int argb) {
  double linear(int shift) {
    final c = ((argb >> shift) & 0xFF) / 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0);
}

/// One foreground and background pair that was checked.
class ContrastResult {
  const ContrastResult({
    required this.foreground,
    required this.background,
    required this.ratio,
    required this.minimum,
    this.theme,
  });

  /// Token paths, `category/name`.
  final String foreground;
  final String background;

  final double ratio;
  final double minimum;

  /// The theme checked, or `null` for the default.
  final String? theme;

  bool get passes => ratio >= minimum;

  @override
  String toString() =>
      '${theme == null ? '' : '[$theme] '}Contrast of "$foreground" on '
      '"$background" is ${ratio.toStringAsFixed(2)}:1, '
      '${passes ? 'meeting' : 'below'} $minimum:1.';
}

/// Checks text colours of [tokens] and its themes against their backgrounds.
///
/// [pairs] names them as (foreground, background), written `category/name` or
/// any spelling with the same camel case. With none, every `onX` colour is
/// checked against its sibling `X` (`on-primary` on `primary`).
///
/// [minimum] is 4.5 for WCAG AA body text; use 3 for large text, 7 for AAA.
/// Throws a [FormatException] if a named colour does not exist.
List<ContrastResult> checkContrast(
  TokenSet tokens, {
  List<(String, String)> pairs = const [],
  double minimum = 4.5,
}) {
  final results = <ContrastResult>[];
  for (final (theme, set) in [
    (null, tokens),
    for (final entry in tokens.themes.entries) (entry.key, entry.value),
  ]) {
    final colors = <String, (String, int)>{
      for (final category in set.categories)
        for (final token in category.tokens)
          Naming.toLowerCamelCase('${category.name}/${token.name}'): (
            '${category.name}/${token.name}',
            token.argb,
          ),
    };
    (String, int) named(String name) =>
        colors[Naming.toLowerCamelCase(name)] ??
        (throw FormatException('No colour token named "$name".'));

    final checked = pairs.isEmpty
        ? _onPairs(set, colors)
        : [for (final (f, b) in pairs) (named(f), named(b))];
    for (final (front, back) in checked) {
      results.add(
        ContrastResult(
          foreground: front.$1,
          background: back.$1,
          ratio: contrastRatio(front.$2, back.$2),
          minimum: minimum,
          theme: theme,
        ),
      );
    }
  }
  return results;
}

List<((String, int), (String, int))> _onPairs(
  TokenSet tokens,
  Map<String, (String, int)> colors,
) {
  final out = <((String, int), (String, int))>[];
  for (final category in tokens.categories) {
    for (final token in category.tokens) {
      final segments = token.name.split('/');
      final words = Naming.words(segments.last);
      if (words.length < 2 || words.first.toLowerCase() != 'on') continue;
      final sibling = [
        category.name,
        ...segments.take(segments.length - 1),
        words.skip(1).join('-'),
      ].join('/');
      final back = colors[Naming.toLowerCamelCase(sibling)];
      if (back != null) {
        out.add((('${category.name}/${token.name}', token.argb), back));
      }
    }
  }
  return out;
}
