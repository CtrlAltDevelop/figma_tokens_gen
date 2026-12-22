import 'models/color_token.dart';

/// One token of any kind: its authored path, its type and a JSON-ready value.
typedef FlatToken = ({String name, String type, Object value});

/// `#RRGGBB`, or `#RRGGBBAA` when not opaque — the form the parser reads.
String hexColor(int argb) {
  final rgb = (argb & 0x00FFFFFF).toRadixString(16).padLeft(6, '0');
  final alpha = (argb >> 24) & 0xFF;
  final suffix = alpha == 255 ? '' : alpha.toRadixString(16).padLeft(2, '0');
  return '#$rgb$suffix'.toUpperCase();
}

/// Every token of [tokens] (not of its themes) as one list, colours first.
///
/// Colours are `#RRGGBB[AA]` strings, spacing and opacity numbers, durations
/// milliseconds, easings `[x1, y1, x2, y2]`; the rest are maps or lists.
List<FlatToken> flattenTokens(TokenSet tokens) => [
      for (final category in tokens.categories)
        for (final t in category.tokens)
          (
            name: '${category.name}/${t.name}',
            type: 'color',
            value: hexColor(t.argb),
          ),
      for (final t in tokens.spacings)
        (name: t.name, type: 'dimension', value: t.value),
      for (final t in tokens.typographies)
        (
          name: t.name,
          type: 'typography',
          value: <String, Object>{
            if (t.fontFamily case final v?) 'fontFamily': v,
            if (t.fontSize case final v?) 'fontSize': v,
            if (t.fontWeight case final v?) 'fontWeight': v,
            if (t.lineHeight case final v?) 'lineHeight': v,
            if (t.letterSpacing case final v?) 'letterSpacing': v,
          },
        ),
      for (final t in tokens.shadows)
        (
          name: t.name,
          type: 'shadow',
          value: [
            for (final l in t.layers)
              {
                'x': l.dx,
                'y': l.dy,
                'blur': l.blur,
                'spread': l.spread,
                'color': hexColor(l.argb),
              },
          ],
        ),
      for (final t in tokens.gradients)
        (
          name: t.name,
          type: 'gradient',
          value: <String, Object>{
            'type': t.kind.name,
            'angle': t.angle,
            'stops': [
              for (final s in t.stops)
                {'color': hexColor(s.argb), 'position': s.position},
            ],
          },
        ),
      for (final t in tokens.borders)
        (
          name: t.name,
          type: 'border',
          value: {
            'color': hexColor(t.argb),
            'width': t.width,
            'style': t.isVisible ? 'solid' : 'none',
          },
        ),
      for (final t in tokens.durations)
        (name: t.name, type: 'duration', value: t.microseconds / 1000),
      for (final t in tokens.easings)
        (name: t.name, type: 'cubicBezier', value: [t.x1, t.y1, t.x2, t.y2]),
      for (final t in tokens.opacities)
        (name: t.name, type: 'opacity', value: t.value),
    ];
