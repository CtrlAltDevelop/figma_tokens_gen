import 'dart:math' as math;

import '../models/color_token.dart';
import '../models/design_tokens.dart';
import '../naming.dart';
import 'dart_source.dart';
import 'token_emitter.dart';

/// Emits a Flutter [`ThemeExtension`][1] carrying every colour token, so the
/// palette travels with the theme instead of being read from constants.
///
/// Where [DartColorsEmitter] gives you `AppColors.primaryMain`, this gives you
/// `context.appColorsTheme.primaryMain`, which a `MaterialApp` can swap for
/// light and dark without the widget tree knowing:
///
/// ```dart
/// MaterialApp(
///   theme: ThemeData(extensions: const [AppColorsTheme.figma]),
///   darkTheme: ThemeData(
///     extensions: [AppColorsTheme.figma.copyWith(surfacePage: Colors.black)],
///   ),
/// );
/// ```
///
/// The exported values are kept as `AppColorsTheme.figma`, the generated
/// `copyWith` covers every token, and `lerp` interpolates them all, so a
/// theme change animates like the rest of Material.
///
/// Spacing, sizing and radius tokens become `double` fields, typography
/// tokens `TextStyle`, shadow tokens `List<BoxShadow>`; `lerp` interpolates
/// each with the matching Flutter function. Each entry of [TokenSet.themes]
/// becomes another const instance beside `figma` — `AppColorsTheme.dark` —
/// holding that theme's values, with the default theme's value for any token
/// the theme does not define.
///
/// [1]: https://api.flutter.dev/flutter/material/ThemeExtension-class.html
class ThemeExtensionEmitter implements TokenEmitter {
  /// Creates an emitter. [className] names the generated extension class and
  /// decides the `BuildContext` getter: `AppColorsTheme` gives
  /// `context.appColorsTheme`.
  const ThemeExtensionEmitter({
    this.className = defaultClassName,
    this.fileName = defaultFileName,
    this.materialImport = materialUiImport,
    this.header,
  });

  /// The instance holding the default theme's values.
  static const String figmaInstance = 'figma';

  /// The generated `ThemeExtension` subclass.
  static const String defaultClassName = 'AppColorsTheme';

  /// The file this emitter writes.
  static const String defaultFileName = 'app_colors_theme.dart';

  /// The import the generated file uses for `Color` and `ThemeExtension`.
  ///
  /// Defaults to `package:material_ui/material_ui.dart`. Pass
  /// [DartColorsEmitter.legacyMaterialImport] on a project still importing
  /// `package:flutter/material.dart`.
  final String materialImport;

  /// Name of the generated `ThemeExtension` subclass.
  final String className;

  @override
  final String fileName;

  /// Replaces the default doc comment at the top of the file.
  final String? header;

  @override
  String emit(TokenSet tokens) {
    final groups = _groupsOf(tokens);
    final fields = [for (final group in groups) ...group.fields];
    final themes = {
      for (final entry in tokens.themes.entries)
        Naming.toLowerCamelCase(entry.key): _literalsOf(entry.value),
    };

    final buffer = StringBuffer();
    writePreamble(
      buffer,
      materialImport: materialImport,
      ignoreForFile: 'constant_identifier_names, non_constant_identifier_names',
      header: header,
    );
    _writeClass(buffer, groups: groups, fields: fields, themes: themes);
    buffer.writeln();
    _writeContextExtension(buffer);
    return buffer.toString();
  }

  /// Every token as a field name nothing else has claimed, kept in its
  /// category so the generated fields stay grouped the way they were authored.
  List<_Group> _groupsOf(TokenSet tokens) {
    final taken = <String>{};
    final groups = <_Group>[];
    for (final category in tokens.categories) {
      if (category.isEmpty) continue;
      // Converted once for the whole category rather than once per token.
      final categoryPart = Naming.toLowerCamelCase(category.name);
      final fields = <_Field>[];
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
            _FieldKind.color,
            'c:${category.name}/${token.name}',
            'Color(${token.hexLiteral})',
          ),
        );
      }
      groups.add(_Group(category: category.name, fields: fields));
    }
    _addOthers(groups, taken, 'spacing', tokens.spacings, _FieldKind.spacing);
    _addOthers(
      groups,
      taken,
      'typography',
      tokens.typographies,
      _FieldKind.typography,
    );
    _addOthers(groups, taken, 'shadows', tokens.shadows, _FieldKind.shadow);
    for (final (shape, kind) in const [
      (GradientKind.linear, _FieldKind.gradient),
      (GradientKind.radial, _FieldKind.radialGradient),
      (GradientKind.sweep, _FieldKind.sweepGradient),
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
    _addOthers(groups, taken, 'borders', tokens.borders, _FieldKind.border);
    _addOthers(
      groups,
      taken,
      'durations',
      tokens.durations,
      _FieldKind.duration,
    );
    _addOthers(groups, taken, 'easings', tokens.easings, _FieldKind.easing);
    _addOthers(
      groups,
      taken,
      'opacities',
      tokens.opacities,
      _FieldKind.opacity,
    );
    return groups;
  }

  void _addOthers(
    List<_Group> groups,
    Set<String> taken,
    String heading,
    List<Object> tokens,
    _FieldKind kind,
  ) {
    if (tokens.isEmpty) return;
    final fields = <_Field>[];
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
    groups.add(_Group(category: heading, fields: fields));
  }

  static _Field _field(
    Set<String> taken,
    String requested,
    String authored,
    _FieldKind kind,
    String key,
    String literal,
  ) {
    final name = uniqueName(requested, taken);
    return _Field(
      name: name,
      kind: kind,
      key: key,
      literal: literal,
      note: name == requested ? null : renameNote('  ', authored, name),
    );
  }

  static String _nameOf(Object token) => switch (token) {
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
  static String _literal(Object token) => switch (token) {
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

  static String _textStyle(TypographyToken t) {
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

  static String _gradient(GradientToken t) {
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

  static String _duration(DurationToken t) => t.microseconds % 1000 == 0
      ? 'Duration(milliseconds: ${t.microseconds ~/ 1000})'
      : 'Duration(microseconds: ${t.microseconds})';

  static String _border(BorderToken t) =>
      'BorderSide(color: Color(0x${t.argb.toRadixString(16).toUpperCase().padLeft(8, '0')}), '
      'width: ${t.width}${t.isVisible ? '' : ', style: BorderStyle.none'})';

  /// Four decimals, and never `-0.0`.
  static double _round(double v) => (v * 10000).round() / 10000 + 0.0;

  static String _shadow(ShadowToken t) {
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
  Map<String, String> _literalsOf(TokenSet tokens) => {
        for (final category in tokens.categories)
          for (final token in category.tokens)
            'c:${category.name}/${token.name}': 'Color(${token.hexLiteral})',
        for (final t in tokens.spacings) 'spacing:${t.name}': _literal(t),
        for (final t in tokens.typographies)
          'typography:${t.name}': _literal(t),
        for (final t in tokens.shadows) 'shadow:${t.name}': _literal(t),
        for (final t in tokens.gradients)
          '${_gradientField(t.kind).name}:${t.name}': _literal(t),
        for (final t in tokens.borders) 'border:${t.name}': _literal(t),
        for (final t in tokens.durations) 'duration:${t.name}': _literal(t),
        for (final t in tokens.easings) 'easing:${t.name}': _literal(t),
        for (final t in tokens.opacities) 'opacity:${t.name}': _literal(t),
      };

  static _FieldKind _gradientField(GradientKind kind) => switch (kind) {
        GradientKind.linear => _FieldKind.gradient,
        GradientKind.radial => _FieldKind.radialGradient,
        GradientKind.sweep => _FieldKind.sweepGradient,
      };

  void _writeClass(
    StringBuffer buffer, {
    required List<_Group> groups,
    required List<_Field> fields,
    required Map<String, Map<String, String>> themes,
  }) {
    buffer
      ..writeln('@immutable')
      ..writeln('class $className extends ThemeExtension<$className> {')
      ..writeln(
        '  const $className('
        '${_named(fields, (f) => '    required this.${f.name},')});',
      )
      ..writeln()
      ..writeln('  /// The values exactly as exported from Figma.')
      ..writeln('  static const $className figma = $className(');
    for (final field in fields) {
      buffer.writeln('    ${field.name}: ${field.literal},');
    }
    buffer
      ..writeln('  );')
      ..writeln();

    final themeNames = <String>{figmaInstance};
    for (final theme in themes.entries) {
      final name = uniqueName(orFallback(theme.key, 'theme'), themeNames);
      buffer
        ..writeln('  /// The `$name` theme, over the default theme\'s values.')
        ..writeln('  static const $className $name = $className(');
      for (final field in fields) {
        buffer.writeln(
          '    ${field.name}: ${theme.value[field.key] ?? field.literal},',
        );
      }
      buffer
        ..writeln('  );')
        ..writeln();
    }

    for (final group in groups) {
      buffer.writeln('  // ${group.category}');
      for (final field in group.fields) {
        if (field.note != null) buffer.write(field.note);
        buffer.writeln('  final ${field.kind.dartType} ${field.name};');
      }
      buffer.writeln();
    }

    _writeCopyWith(buffer, fields);
    buffer.writeln();
    _writeLerp(buffer, fields);
    buffer.writeln('}');
  }

  void _writeCopyWith(StringBuffer buffer, List<_Field> fields) {
    buffer
      ..writeln('  @override')
      ..writeln(
        '  $className copyWith('
        '${_named(fields, (f) => '    ${f.kind.dartType}? ${f.name},')}) =>',
      )
      ..writeln('      $className(');
    for (final field in fields) {
      buffer.writeln(
        '        ${field.name}: ${field.name} ?? this.${field.name},',
      );
    }
    buffer.writeln('      );');
  }

  void _writeLerp(StringBuffer buffer, List<_Field> fields) {
    buffer
      ..writeln('  @override')
      ..writeln(
        '  $className lerp(ThemeExtension<$className>? other, double t) {',
      )
      // A theme may hold another extension of the same type parameter; Flutter
      // calls lerp with whatever it finds, so the cast has to be checked.
      ..writeln('    if (other is! $className) return this;')
      ..writeln('    return $className(');
    for (final field in fields) {
      buffer.writeln('      ${field.name}: ${field.kind.lerp(field.name)},');
    }
    buffer
      ..writeln('    );')
      ..writeln('  }');
  }

  void _writeContextExtension(StringBuffer buffer) {
    final getter = orFallback(Naming.toLowerCamelCase(className), 'colors');
    buffer
      ..writeln('/// `context.$getter`, in place of')
      ..writeln('/// `Theme.of(context).extension<$className>()!`.')
      ..writeln('///')
      ..writeln('/// Falls back to [$className.figma] when the theme carries')
      ..writeln('/// no $className, so a widget never reads a null palette.')
      ..writeln('extension ${className}Context on BuildContext {')
      ..writeln('  /// The colour tokens this theme carries.')
      ..writeln('  $className get $getter =>')
      ..writeln(
        '      Theme.of(this).extension<$className>() ?? $className.figma;',
      )
      ..writeln('}');
  }

  /// The named-parameter block, or nothing at all: `({})` does not parse, and
  /// a token set can legitimately be empty when the library is driven
  /// directly.
  static String _named(List<_Field> fields, String Function(_Field) line) =>
      fields.isEmpty ? '' : '{\n${fields.map(line).join('\n')}\n  }';
}

enum _FieldKind {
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

  const _FieldKind(this.dartType);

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
class _Field {
  const _Field({
    required this.name,
    required this.kind,
    required this.key,
    required this.literal,
    required this.note,
  });

  final String name;
  final _FieldKind kind;
  final String key;
  final String literal;
  final String? note;
}

/// The fields authored under one category.
class _Group {
  const _Group({required this.category, required this.fields});

  final String category;
  final List<_Field> fields;
}
