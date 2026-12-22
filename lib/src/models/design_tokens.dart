import 'package:meta/meta.dart';

/// A spacing, sizing or radius token: one number of logical pixels.
@immutable
class SpacingToken {
  const SpacingToken({required this.name, required this.value});

  /// The path as authored, category included: `space/4`.
  final String name;
  final double value;

  @override
  bool operator ==(Object other) =>
      other is SpacingToken && other.name == name && other.value == value;

  @override
  int get hashCode => Object.hash(name, value);

  @override
  String toString() => 'SpacingToken($name, $value)';
}

/// One layer of a [ShadowToken].
@immutable
class ShadowLayer {
  const ShadowLayer({
    required this.argb,
    this.dx = 0,
    this.dy = 0,
    this.blur = 0,
    this.spread = 0,
  });

  final int argb;
  final double dx;
  final double dy;
  final double blur;
  final double spread;

  @override
  bool operator ==(Object other) =>
      other is ShadowLayer &&
      other.argb == argb &&
      other.dx == dx &&
      other.dy == dy &&
      other.blur == blur &&
      other.spread == spread;

  @override
  int get hashCode => Object.hash(argb, dx, dy, blur, spread);
}

/// A drop shadow, possibly of several layers.
@immutable
class ShadowToken {
  const ShadowToken({required this.name, required this.layers});

  final String name;
  final List<ShadowLayer> layers;

  @override
  bool operator ==(Object other) =>
      other is ShadowToken &&
      other.name == name &&
      other.layers.length == layers.length &&
      [
        for (var i = 0; i < layers.length; i++) layers[i] == other.layers[i],
      ].every((same) => same);

  @override
  int get hashCode => Object.hash(name, Object.hashAll(layers));
}

/// A text style. Every part is optional: a style exported with only a size
/// and a weight is still a style.
@immutable
class TypographyToken {
  const TypographyToken({
    required this.name,
    this.fontFamily,
    this.fontSize,
    this.fontWeight,
    this.lineHeight,
    this.letterSpacing,
  });

  final String name;
  final String? fontFamily;
  final double? fontSize;

  /// A CSS weight, 100 to 900.
  final int? fontWeight;

  /// A multiple of the font size, which is what `TextStyle.height` takes.
  final double? lineHeight;
  final double? letterSpacing;

  @override
  bool operator ==(Object other) =>
      other is TypographyToken &&
      other.name == name &&
      other.fontFamily == fontFamily &&
      other.fontSize == fontSize &&
      other.fontWeight == fontWeight &&
      other.lineHeight == lineHeight &&
      other.letterSpacing == letterSpacing;

  @override
  int get hashCode => Object.hash(
        name,
        fontFamily,
        fontSize,
        fontWeight,
        lineHeight,
        letterSpacing,
      );
}

/// One colour stop of a [GradientToken].
@immutable
class GradientStop {
  const GradientStop({required this.argb, required this.position});

  final int argb;

  /// Where the stop sits along the gradient, 0 to 1.
  final double position;

  @override
  bool operator ==(Object other) =>
      other is GradientStop && other.argb == argb && other.position == position;

  @override
  int get hashCode => Object.hash(argb, position);
}

/// The shape of a [GradientToken].
enum GradientKind { linear, radial, sweep }

/// A gradient: colour stops along a CSS-style [angle], around a centre, or
/// around a circle, as [kind] says.
@immutable
class GradientToken {
  const GradientToken({
    required this.name,
    required this.stops,
    this.angle = 180,
    this.kind = GradientKind.linear,
  });

  final GradientKind kind;

  final String name;
  final List<GradientStop> stops;

  /// Degrees, as in CSS. Linear: 0 runs bottom to top, 90 left to right, 180
  /// (the default) top to bottom. Sweep: where it starts, clockwise from the
  /// top, 0 by default. A radial gradient ignores it.
  final double angle;

  @override
  bool operator ==(Object other) =>
      other is GradientToken &&
      other.name == name &&
      other.kind == kind &&
      other.angle == angle &&
      other.stops.length == stops.length &&
      [
        for (var i = 0; i < stops.length; i++) stops[i] == other.stops[i],
      ].every((same) => same);

  @override
  int get hashCode => Object.hash(name, kind, angle, Object.hashAll(stops));
}

/// A border or stroke: one [BorderSide].
@immutable
class BorderToken {
  const BorderToken({
    required this.name,
    required this.argb,
    this.width = 1,
    this.isVisible = true,
  });

  final String name;
  final int argb;
  final double width;

  /// `false` for a style of `none`; any other style is drawn solid, the only
  /// one `BorderSide` has besides none.
  final bool isVisible;

  @override
  bool operator ==(Object other) =>
      other is BorderToken &&
      other.name == name &&
      other.argb == argb &&
      other.width == width &&
      other.isVisible == isVisible;

  @override
  int get hashCode => Object.hash(name, argb, width, isVisible);
}

/// A duration, kept in whole microseconds.
@immutable
class DurationToken {
  const DurationToken({required this.name, required this.microseconds});

  final String name;
  final int microseconds;

  @override
  bool operator ==(Object other) =>
      other is DurationToken &&
      other.name == name &&
      other.microseconds == microseconds;

  @override
  int get hashCode => Object.hash(name, microseconds);
}

/// An easing curve: a cubic Bezier through (0,0) and (1,1) with control
/// points (x1, y1) and (x2, y2).
@immutable
class EasingToken {
  const EasingToken({
    required this.name,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
  });

  final String name;
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  @override
  bool operator ==(Object other) =>
      other is EasingToken &&
      other.name == name &&
      other.x1 == x1 &&
      other.y1 == y1 &&
      other.x2 == x2 &&
      other.y2 == y2;

  @override
  int get hashCode => Object.hash(name, x1, y1, x2, y2);
}

/// An opacity, 0 (transparent) to 1 (opaque).
@immutable
class OpacityToken {
  const OpacityToken({required this.name, required this.value});

  final String name;
  final double value;

  @override
  bool operator ==(Object other) =>
      other is OpacityToken && other.name == name && other.value == value;

  @override
  int get hashCode => Object.hash(name, value);
}

/// Why a token did not make it into the generated file.
enum TokenIssueKind {
  /// An alias names a token that does not exist.
  unresolvedReference,

  /// An alias chain that leads back to itself.
  aliasCycle,

  /// An alias chain longer than the parser follows.
  aliasTooDeep,

  /// An alias names a group, not a single token.
  referenceToGroup,

  /// A value that could not be read as the type the token declares.
  invalidValue,

  /// A token at the document root, outside any category.
  rootToken,
}

/// One token that was skipped, and why.
@immutable
class TokenIssue {
  const TokenIssue({
    required this.kind,
    required this.token,
    required this.message,
    this.theme,
  });

  final TokenIssueKind kind;

  /// The theme the issue was found in, or `null` for the default theme.
  final String? theme;

  /// The token's path as authored, `category/name`.
  final String token;

  /// The sentence the CLI prints, also kept in `TokenSet.warnings`.
  final String message;

  /// This issue, attributed to [theme].
  TokenIssue inTheme(String theme) =>
      TokenIssue(kind: kind, token: token, message: message, theme: theme);

  @override
  String toString() => message;
}
