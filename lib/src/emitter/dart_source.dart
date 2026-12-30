/// Pieces every emitter that writes Dart source needs: safe string literals,
/// member names nothing else has claimed, and the comment that explains a
/// rename. Internal to the package.
library;

/// Flutter 3.47 moved the Material widgets into their own `material_ui`
/// package; `dart fix --code=migrate_design_widgets` rewrites imports to it.
const String materialUiImport = 'package:material_ui/material_ui.dart';

/// The pre-3.47 import, for projects that have not migrated yet.
const String flutterMaterialImport = 'package:flutter/material.dart';

/// The doc comment a generated file opens with when the caller supplies none.
const String defaultHeader = 'Colour tokens exported from Figma.\n'
    '\n'
    'To update: change the token in Figma, re-export the JSON, then\n'
    'run the generator again. Editing this file by hand will be lost.';

/// Writes the do-not-edit banner, the import and the file's doc comment.
///
/// [ignoreForFile] is the analyser ignore the generated names need: token
/// names are the designer's, not Dart's, and the two emitters declare them in
/// different places.
void writePreamble(
  StringBuffer buffer, {
  required String materialImport,
  required String ignoreForFile,
  String? header,
}) {
  buffer
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
    ..writeln('// Regenerate with: dart run figma_tokens_gen')
    ..writeln('// ignore_for_file: $ignoreForFile')
    ..writeln()
    ..writeln("import '${escapeLiteral(materialImport)}';")
    ..writeln();
  for (final line in (header ?? defaultHeader).split('\n')) {
    buffer.writeln(line.isEmpty ? '///' : '/// $line');
  }
}

/// Escapes [value] for use inside a single-quoted Dart string literal, so a
/// token named `it's` or `a$b` cannot break the generated file.
String escapeLiteral(String value) {
  // Almost no token name contains any of these, and the replacement chain is
  // five passes over the string. One pass decides whether to pay for them.
  if (!_needsEscaping(value)) return value;
  return value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$')
      // A raw newline inside a single-quoted literal does not compile.
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
}

bool _needsEscaping(String value) {
  for (var i = 0; i < value.length; i++) {
    switch (value.codeUnitAt(i)) {
      case 0x5C: // \
      case 0x27: // '
      case 0x24: // $
      case 0x0A: // newline
      case 0x0D: // carriage return
        return true;
    }
  }
  return false;
}

/// Returns [candidate] if nothing has claimed it yet, otherwise the first
/// numbered variant that is free, recording the result in [taken].
///
/// Flattening nested groups makes collisions reachable: `brand/primary` and
/// `brandPrimary` under the same category both want `brandPrimary`. Two
/// members of that name would not compile, and two identical keys in a
/// `const` map literal are an error outright — so uniqueness is enforced
/// here, deterministically, and the rename is called out in the output.
String uniqueName(String candidate, Set<String> taken) {
  if (taken.add(candidate)) return candidate;
  for (var suffix = 2;; suffix++) {
    final variant = '$candidate$suffix';
    if (taken.add(variant)) return variant;
  }
}

/// The comment written above a member the collision rule had to rename.
///
/// [against] finishes the first sentence — what the name collided with.
/// Split across two lines so the generated file stays inside 80 columns for
/// realistic token names.
String renameNote(
  String indent,
  String authored,
  String emitted, {
  String against = 'token in this category',
}) =>
    '$indent// `${commentSafe(authored)}` collides with an earlier $against.\n'
    '$indent// Renamed to `$emitted`.\n';

/// Members every Dart class already has; a static or field of one of these
/// names would not compile.
const Set<String> objectMembers = {
  'hashCode',
  'noSuchMethod',
  'runtimeType',
  'toString',
};

/// [text] on one line, so a token name cannot end the comment it is written in.
String commentSafe(String text) =>
    text.replaceAll(RegExp('[\r\n\u2028\u2029]+'), ' ');

/// [name], or [fallback] when the authored name held nothing a Dart
/// identifier can be made from.
String orFallback(String name, String fallback) =>
    name.isEmpty ? fallback : name;
