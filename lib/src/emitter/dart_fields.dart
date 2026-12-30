/// The const Dart fields a token set turns into, shared by the emitters that
/// declare every kind of token. Internal to the package.
library;

import 'dart:math' as math;

import '../models/color_token.dart';
import '../models/design_tokens.dart';
import '../naming.dart';
import 'dart_source.dart';

/// Every token as a field name nothing else has claimed, kept in its
/// category so the generated fields stay grouped the way they were authored.
List<Group> groupsOf(
  TokenSet tokens, {
  Set<String> reserved = const {},
}) {
  final taken = {...objectMembers, ...reserved};
  final groups = <Group>[];
  for (final category in tokens.categories) {
    if (category.isEmpty) continue;
    // Converted once for the whole category rather than once per token.
    final categoryPart = Naming.toLowerCamelCase(category.name);
    final fields = <Field>[];
    for (final token in category.tokens) {
      final requested = orFallback(
        Naming.memberNameOf(categoryPart, token.name),
        'color',
      );
      fields.add(
        _field(
          taken,
          requested,
          token.name,
          FieldKind.color,
          'c:${category.name}/${token.name}',
          'Color(${token.hexLiteral})',
        ),
      );
    }
    groups.add(Group(category: category.name, fields: fields));
  }
  _addOthers(groups, taken, 'spacing', tokens.spacings, FieldKind.spacing);
  _addOthers(
    groups,
    taken,
    'typography',
    tokens.typographies,
    FieldKind.typography,
  );
  _addOthers(groups, taken, 'shadows', tokens.shadows, FieldKind.shadow);
  for (final (shape, kind) in const [
    (GradientKind.linear, FieldKind.gradient),
    (GradientKind.radial, FieldKind.radialGradient),
    (GradientKind.sweep, FieldKind.sweepGradient),
  ]) {
    _addOthers(
      groups,
      taken,
      // One heading per class, so the groups stay distinct.
      shape == GradientKind.linear ? 'gradients' : '${shape.name}Gradients',
      [
        for (final t in tokens.gradients)
          if (t.kind == shape) t,
      ],
      kind,
    );
  }
  _addOthers(groups, taken, 'borders', tokens.borders, FieldKind.border);
  _addOthers(
    groups,
    taken,
    'durations',
    tokens.durations,
    FieldKind.duration,
  );
  _addOthers(groups, taken, 'easings', tokens.easings, FieldKind.easing);
  _addOthers(
    groups,
    taken,
    'opacities',
    tokens.opacities,
    FieldKind.opacity,
  );
  return groups;
}

void _addOthers(
  List<Group> groups,
  Set<String> taken,
  String heading,
  List<Object> tokens,
  FieldKind kind,
) {
  if (tokens.isEmpty) return;
  final fields = <Field>[];
  for (final token in tokens) {
    final name = _nameOf(token);
    final requested = orFallback(Naming.toLowerCamelCase(name), heading);
    fields.add(
      _field(
        taken,
        requested,
        name,
        kind,
        '${kind.name}:$name',
        _literal(token),
      ),
    );
  }
  groups.add(Group(category: heading, fields: fields));
}

Field _field(
  Set<String> taken,
  String requested,
  String authored,
  FieldKind kind,
  String key,
  String literal,
) {
  final name = uniqueName(requested, taken);
  return Field(
    name: name,
    kind: kind,
    key: key,
    literal: literal,
    note: name == requested
        ? null
        : renameNote(
            '  ',
            authored,
            name,
            against: {...objectMembers, 'type', 'copyWith', 'lerp'}
                    .contains(requested)
                ? 'member of the class'
                : 'token in this category',
          ),
  );
}

String _nameOf(Object token) => switch (token) {
      SpacingToken() => token.name,
      TypographyToken() => token.name,
      ShadowToken() => token.name,
      GradientToken() => token.name,
      BorderToken() => token.name,
      DurationToken() => token.name,
      EasingToken() => token.name,
      OpacityToken() => token.name,
      _ => throw ArgumentError.value(token, 'token'),
    };

/// The Dart expression for one non-colour token.
String _literal(Object token) => switch (token) {
      SpacingToken() => '${token.value}',
      TypographyToken() => _textStyle(token),
      ShadowToken() => _shadow(token),
      GradientToken() => _gradient(token),
      BorderToken() => _border(token),
      DurationToken() => _duration(token),
      EasingToken() =>
        'Cubic(${token.x1}, ${token.y1}, ${token.x2}, ${token.y2})',
      OpacityToken() => '${token.value}',
      _ => throw ArgumentError.value(token, 'token'),
    };

String _textStyle(TypographyToken t) {
  final weight = t.fontWeight;
  final parts = [
    if (t.fontFamily != null) "fontFamily: '${escapeLiteral(t.fontFamily!)}'",
    if (t.fontSize != null) 'fontSize: ${t.fontSize}',
    if (weight != null) 'fontWeight: FontWeight.w$weight',
    if (t.lineHeight != null) 'height: ${t.lineHeight}',
    if (t.letterSpacing != null) 'letterSpacing: ${t.letterSpacing}',
  ];
  return 'TextStyle(${parts.join(', ')})';
}

String _gradient(GradientToken t) {
  final radians = t.angle * math.pi / 180;
  final x = _round(math.sin(radians));
  final y = _round(-math.cos(radians));
  String alignment(double dx, double dy) =>
      'Alignment(${_round(dx)}, ${_round(dy)})';
  final colors = [
    for (final s in t.stops)
      'Color(0x${s.argb.toRadixString(16).toUpperCase().padLeft(8, '0')})',
  ];
  final shape = switch (t.kind) {
    GradientKind.linear => 'LinearGradient(begin: ${alignment(-x, -y)}, '
        'end: ${alignment(x, y)}, ',
    GradientKind.radial => 'RadialGradient(',
    // Flutter's sweep starts at three o'clock, CSS's at twelve.
    GradientKind.sweep => 'SweepGradient(transform: '
        'GradientRotation(${_round((t.angle - 90) * math.pi / 180)}), ',
  };
  return '${shape}colors: <Color>[${colors.join(', ')}], '
      'stops: <double>[${t.stops.map((s) => s.position).join(', ')}])';
}

String _duration(DurationToken t) => t.microseconds % 1000 == 0
    ? 'Duration(milliseconds: ${t.microseconds ~/ 1000})'
    : 'Duration(microseconds: ${t.microseconds})';

String _border(BorderToken t) =>
    'BorderSide(color: Color(0x${t.argb.toRadixString(16).toUpperCase().padLeft(8, '0')}), '
    'width: ${t.width}${t.isVisible ? '' : ', style: BorderStyle.none'})';

/// Four decimals, and never `-0.0`.
double _round(double v) => (v * 10000).round() / 10000 + 0.0;

String _shadow(ShadowToken t) {
  final layers = [
    for (final l in t.layers)
      'BoxShadow(color: Color(0x${l.argb.toRadixString(16).toUpperCase().padLeft(8, '0')}), '
          'offset: Offset(${l.dx}, ${l.dy}), blurRadius: ${l.blur}, '
          'spreadRadius: ${l.spread})',
  ];
  return '<BoxShadow>[${layers.join(', ')}]';
}

/// The expression of every token of [tokens] by key, for a theme to look
/// its values up against the default theme's fields.
Map<String, String> literalsOf(TokenSet tokens) => {
      for (final category in tokens.categories)
        for (final token in category.tokens)
          'c:${category.name}/${token.name}': 'Color(${token.hexLiteral})',
      for (final t in tokens.spacings) 'spacing:${t.name}': _literal(t),
      for (final t in tokens.typographies) 'typography:${t.name}': _literal(t),
      for (final t in tokens.shadows) 'shadow:${t.name}': _literal(t),
      for (final t in tokens.gradients)
        '${_gradientField(t.kind).name}:${t.name}': _literal(t),
      for (final t in tokens.borders) 'border:${t.name}': _literal(t),
      for (final t in tokens.durations) 'duration:${t.name}': _literal(t),
      for (final t in tokens.easings) 'easing:${t.name}': _literal(t),
      for (final t in tokens.opacities) 'opacity:${t.name}': _literal(t),
    };

FieldKind _gradientField(GradientKind kind) => switch (kind) {
      GradientKind.linear => FieldKind.gradient,
      GradientKind.radial => FieldKind.radialGradient,
      GradientKind.sweep => FieldKind.sweepGradient,
    };

enum FieldKind {
  color('Color'),
  spacing('double'),
  typography('TextStyle'),
  shadow('List<BoxShadow>'),
  gradient('LinearGradient'),
  radialGradient('RadialGradient'),
  sweepGradient('SweepGradient'),
  border('BorderSide'),
  duration('Duration'),
  easing('Cubic'),
  opacity('double');

  const FieldKind(this.dartType);

  final String dartType;

  /// The expression interpolating field [n] with the same field of `other`.
  String lerp(String n) => switch (this) {
        color => 'Color.lerp($n, other.$n, t)!',
        spacing => '$n + (other.$n - $n) * t',
        typography => 'TextStyle.lerp($n, other.$n, t)!',
        shadow => 'BoxShadow.lerpList($n, other.$n, t)!',
        gradient => 'LinearGradient.lerp($n, other.$n, t)!',
        radialGradient => 'RadialGradient.lerp($n, other.$n, t)!',
        sweepGradient => 'SweepGradient.lerp($n, other.$n, t)!',
        border => 'BorderSide.lerp($n, other.$n, t)',
        duration => 'Duration(microseconds: ($n.inMicroseconds + '
            '(other.$n - $n).inMicroseconds * t).round())',
        // A curve has no meaningful in-between; switch at the halfway point.
        easing => 't < 0.5 ? $n : other.$n',
        opacity => '$n + (other.$n - $n) * t',
      };
}

/// One token as it will be declared: the field name finally used, its type,
/// the Dart expression of its default value, and the note explaining a rename
/// when the name was already taken. [key] identifies the token across themes.
class Field {
  const Field({
    required this.name,
    required this.kind,
    required this.key,
    required this.literal,
    required this.note,
  });

  final String name;
  final FieldKind kind;
  final String key;
  final String literal;
  final String? note;
}

/// The fields authored under one category.
class Group {
  const Group({required this.category, required this.fields});

  final String category;
  final List<Field> fields;
}
