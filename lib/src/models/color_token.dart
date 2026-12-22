import 'package:meta/meta.dart';

import 'design_tokens.dart';

/// A single design token resolved to a concrete ARGB colour.
@immutable
class ColorToken {
  const ColorToken({required this.name, required this.argb});

  /// The token name exactly as authored in Figma (for example `extraLight`).
  ///
  /// For a token nested below the category, this is the remaining path joined
  /// with `/` — `color/brand/primary` gives a category of `color` and a name
  /// of `brand/primary`. `Naming` treats `/` as a word separator, so the
  /// generated member is `colorBrandPrimary`.
  final String name;

  /// The fully opaque-or-transparent 32-bit ARGB value.
  final int argb;

  /// The value formatted as a Dart integer literal, e.g. `0xFF1A2B3C`.
  String get hexLiteral =>
      '0x${argb.toRadixString(16).toUpperCase().padLeft(8, '0')}';

  @override
  bool operator ==(Object other) =>
      other is ColorToken && other.name == name && other.argb == argb;

  @override
  int get hashCode => Object.hash(name, argb);

  @override
  String toString() => 'ColorToken($name, $hexLiteral)';
}

/// A named group of [ColorToken]s, corresponding to a top-level key in the
/// exported Figma JSON (for example `primary`, `background`, `text`).
@immutable
class TokenCategory {
  const TokenCategory({required this.name, required this.tokens});

  /// The category name exactly as authored in Figma.
  final String name;

  final List<ColorToken> tokens;

  bool get isEmpty => tokens.isEmpty;
  bool get isNotEmpty => tokens.isNotEmpty;

  @override
  String toString() => 'TokenCategory($name, ${tokens.length} tokens)';
}

/// The complete result of parsing one or more Figma token files.
@immutable
class TokenSet {
  const TokenSet(
    this.categories, {
    this.warnings = const [],
    this.spacings = const [],
    this.shadows = const [],
    this.typographies = const [],
    this.gradients = const [],
    this.borders = const [],
    this.durations = const [],
    this.easings = const [],
    this.opacities = const [],
    this.themes = const {},
    this.issues = const [],
  });

  final List<TokenCategory> categories;

  /// Human-readable notes about tokens that were understood but skipped — an
  /// alias pointing at a token that does not exist, a reference cycle.
  ///
  /// Parsing does not fail on these, because one bad alias in a large export
  /// should not block generating the rest. They are reported so a typo does
  /// not vanish silently: the CLI prints them to stderr, and `--strict` turns
  /// them into a non-zero exit for CI.
  final List<String> warnings;

  /// Spacing, sizing and radius tokens (`$type` dimension, spacing, sizing,
  /// borderRadius).
  final List<SpacingToken> spacings;

  /// Shadow tokens (`$type` shadow or boxShadow).
  final List<ShadowToken> shadows;

  /// Text styles (`$type` typography).
  final List<TypographyToken> typographies;

  /// Gradients (`$type` gradient, radialGradient or sweepGradient).
  final List<GradientToken> gradients;

  /// Borders and strokes (`$type` border or stroke).
  final List<BorderToken> borders;

  /// Durations (`$type` duration).
  final List<DurationToken> durations;

  /// Easing curves (`$type` cubicBezier or easing).
  final List<EasingToken> easings;

  /// Opacities (`$type` opacity).
  final List<OpacityToken> opacities;

  /// Variants of this set by theme name — `dark` — each a complete set
  /// resolved with that theme's overrides. This set is the default theme.
  final Map<String, TokenSet> themes;

  /// The same notes as [warnings], with the token and the reason as data.
  final List<TokenIssue> issues;

  /// Total number of colour tokens across every category.
  int get colorCount =>
      categories.fold(0, (sum, category) => sum + category.tokens.length);

  /// Colours, spacings, shadows and text styles together.
  int get tokenCount =>
      colorCount +
      spacings.length +
      shadows.length +
      typographies.length +
      gradients.length +
      borders.length +
      durations.length +
      easings.length +
      opacities.length;

  bool get isEmpty =>
      categories.every((category) => category.isEmpty) &&
      spacings.isEmpty &&
      shadows.isEmpty &&
      typographies.isEmpty &&
      gradients.isEmpty &&
      borders.isEmpty &&
      durations.isEmpty &&
      easings.isEmpty &&
      opacities.isEmpty;

  /// A copy of this set carrying [themes].
  TokenSet withThemes(Map<String, TokenSet> themes) => TokenSet(
        categories,
        warnings: warnings,
        spacings: spacings,
        shadows: shadows,
        typographies: typographies,
        gradients: gradients,
        borders: borders,
        durations: durations,
        easings: easings,
        opacities: opacities,
        themes: themes,
        issues: issues,
      );
}
