/// Tokens Studio colour modifiers: `lighten`, `darken`, `mix` and `alpha`,
/// with its formulas, in the `srgb` and `hsl` spaces. Internal to the package.
library;

import 'dart:math' as math;

/// The modifier a token node carries under `$extensions`, if any.
Map<String, Object?>? modifierOf(Object? node) {
  if (node is! Map<String, Object?>) return null;
  final extensions = node[r'$extensions'] ?? node['extensions'];
  if (extensions is! Map<String, Object?>) return null;
  final studio = extensions['studio.tokens'];
  if (studio is! Map<String, Object?>) return null;
  final modify = studio['modify'];
  return modify is Map<String, Object?> ? modify : null;
}

/// [argb] changed by [type] by [amount] (0 to 1) in [space]; [other] is the
/// colour `mix` mixes towards. `null` for anything unsupported.
int? modifyColor(
  int argb, {
  required String type,
  required double amount,
  String space = 'srgb',
  int? other,
}) {
  final t = amount.clamp(0.0, 1.0);
  if (type == 'alpha') {
    return ((t * 255).round() << 24) | (argb & 0x00FFFFFF);
  }
  if (space == 'srgb') {
    final target = switch (type) {
      'lighten' => 0x00FFFFFF,
      'darken' => 0,
      'mix' => other,
      _ => null,
    };
    if (target == null) return null;
    int channel(int shift) {
      final from = (argb >> shift) & 0xFF;
      return (from + (((target >> shift) & 0xFF) - from) * t).round();
    }

    return (argb & 0xFF000000) |
        (channel(16) << 16) |
        (channel(8) << 8) |
        channel(0);
  }
  if (space == 'hsl' && (type == 'lighten' || type == 'darken')) {
    return _shiftLightness(argb, type == 'lighten', t);
  }
  return null;
}

int _shiftLightness(int argb, bool lighten, double t) {
  final r = ((argb >> 16) & 0xFF) / 255;
  final g = ((argb >> 8) & 0xFF) / 255;
  final b = (argb & 0xFF) / 255;
  final high = math.max(r, math.max(g, b));
  final low = math.min(r, math.min(g, b));
  final lightness = (high + low) / 2;
  final next = lighten ? lightness + (1 - lightness) * t : lightness * (1 - t);
  final delta = high - low;
  final saturation = delta == 0 ? 0.0 : delta / (1 - (2 * lightness - 1).abs());
  final hue = delta == 0
      ? 0.0
      : high == r
          ? ((g - b) / delta) % 6
          : high == g
              ? (b - r) / delta + 2
              : (r - g) / delta + 4;

  final chroma = (1 - (2 * next - 1).abs()) * saturation;
  int channel(double offset) {
    final k = (offset + hue * 2) % 12;
    final value =
        next - chroma / 2 * math.max(-1.0, math.min(k - 3, math.min(9 - k, 1)));
    return (value * 255).round().clamp(0, 255);
  }

  return (argb & 0xFF000000) |
      (channel(0) << 16) |
      (channel(8) << 8) |
      channel(4);
}
