# Changelog

## 1.6.0 - 2026-12-30

### Added

- `constants`, `scss`, `markdown` and `dtcg` emitters (`DartConstantsEmitter`,
  `ScssEmitter`, `MarkdownEmitter`, `DtcgEmitter`).
- `--swatches` / `DartColorsEmitter.emitSwatches`: `MaterialColor` swatches.
- `--prefix` and `--css-dark-media` / `CssVariablesEmitter.prefix` and
  `darkMediaQuery`.
- `--type` / `--exclude-type`, `TokenSet.filterTypes`, and
  `TokenConverter.convert(includeTypes:, excludeTypes:)`.
- `--stdout`, `convert(dryRun: true)` and `ConversionResult.source`.
- `--header-file`.
- `--diff-format markdown|json` / `TokenDiff.toMarkdown`, and
  `--fail-on-removed`.

### Fixed

- In a 0–255 `{"r", "g", "b"}` colour, a channel of `1` was read as 255.
- `NaN` or infinite values crashed the run or were written into the generated
  file; they are now skipped and reported.
- A newline in a category or token name broke out of the generated comment.
- A token named `hashCode`, `toString`, `copyWith`, `type` and the like, or
  like a theme, generated a file that did not compile; it is now renamed.
- Comments in a config file with CRLF line endings became part of the value.
- Large exports could fail with "Too many open files".

### Performance

- Dimension expressions that reference each other are evaluated once per
  token; their cost grew exponentially with the length of the chain.

## 1.5.1

No change to the package's API or behaviour.

- Search engines: canonical URL, clearer title, description and introduction on the published web page.
- CI: updated the GitHub Actions versions used by the workflows.

## 1.5.0

### Added

- `css`, `json` and `material` emitters (`CssVariablesEmitter`,
  `JsonManifestEmitter`, `MaterialThemeEmitter`).
- A `figma_tokens_gen.yaml` config file and `--config`.
- `--include` / `--exclude` category filters.
- Radial and sweep gradients; `GradientToken.kind`.
- `--color-modifiers` for Tokens Studio colour modifiers (off by default).
- Arithmetic in dimension tokens.
- WCAG contrast check (`--contrast`, `checkContrast`).
- Token diff (`--diff`, `TokenDiff`).

### Fixed

- Warnings raised only by a theme are printed, and fail `--strict`.
- A theme override without `$type` keeps the type of the token it overrides.
- Aliases to names containing a dot resolve.
- `--check` notices changes inside string literals.
- `--watch` notices a temporary file renamed onto a token file.

### Changed

- The minimum Dart SDK is now 3.4 (was 3.12).
- Themes are faster to parse: the base tokens are merged once.
- Because of the fixes, `--strict` or `--check` may now fail where it passed,
  and theme values that were ignored now reach the output.
- A dimension written as arithmetic is now computed instead of skipped.

## 1.4.0

### Added

- **Spacing, typography and shadow tokens.** `dimension`, `spacing`, `sizing`
  and `borderRadius` tokens become `double` fields, `typography` tokens
  `TextStyle`, `shadow` and `boxShadow` tokens `List<BoxShadow>`, in the
  `theme-extension` output. `copyWith` and `lerp` cover them (`TextStyle.lerp`,
  `BoxShadow.lerpList`). Aliases resolve inside composite values too.
  `TokenSet` gains `spacings`, `typographies` and `shadows`; the `colors`
  emitter and a colours-only `theme-extension` output are unchanged.
- **Opacity tokens.** `opacity` tokens (`0.38` or `"38%"`) become `double`
  fields in the `theme-extension` output, interpolated by `lerp`. Out-of-range
  values are reported. `TokenSet` gains `opacities`.
- **Gradient, border, duration and easing tokens.** In the `theme-extension`
  output, `gradient` tokens become `LinearGradient` fields (stops with optional
  positions, an `angle`), `border` and `stroke` tokens `BorderSide`, `duration`
  tokens `Duration` (`"150ms"`, `"0.5s"`, bare milliseconds) and `cubicBezier`
  or `easing` tokens `Cubic`. `copyWith` and `lerp` cover them; an easing
  switches at `t = 0.5`. A gradient with fewer than two stops, a border without
  a colour, an unreadable duration and an easing x outside 0 to 1 are reported.
  `TokenSet` gains `gradients`, `borders`, `durations` and `easings`.
- **Themes.** `--theme name=path` (repeatable) merges a directory of overrides
  over `--input` and resolves aliases against the result, then emits a const
  instance per theme — `AppColorsTheme.dark` — beside `figma`. Library:
  `TokenConverter.convert(themePaths: …)`, `TokenParser.parseThemes`,
  `TokenSet.themes`. `--watch` watches theme directories too.
- **A report of invalid and unresolved tokens.** `--report path` writes counts
  by kind and every skipped token, per theme, as JSON (`.json`) or text, or
  prints text with `-`. `TokenSet.issues` carries each as a `TokenIssue` with a
  `TokenIssueKind`; `TokenReport` renders them. `TokenSet.warnings` is
  unchanged.

### Changed

- **Incremental processing.** A `TokenConverter` reuses the decoded document of
  any file whose size and modification time are unchanged, so a `--watch`
  rerun rereads only what was saved. `ConversionResult.reparsedFiles` says how
  many were read; `TokenConverter(incremental: false)` turns it off.
- A token set with only spacing, typography or shadow tokens is no longer
  rejected as having "no colour tokens".

## 1.3.1

- Licensed under BSD-3-Clause. Requires a newer Dart SDK; dependencies upgraded. No change to the public API.

## 1.3.0

### Added

- **A live playground.** <https://ctrlaltdevelop.github.io/figma_tokens_gen/>
  takes a pasted token export and shows the swatches and the generated Dart —
  either emitter — as you type, running the real parser and emitter in the
  browser. The source is in [`demo/`](demo); it is not part of the published
  package.
- **A `ThemeExtension` emitter**, the alternative back-end the `TokenEmitter`
  interface was always for. `--emitter theme-extension` generates a
  `ThemeExtension` subclass instead of a constants class: the exported values
  as `AppColorsTheme.figma`, a `copyWith` and a `lerp` covering every token,
  and a `context.appColorsTheme` getter. Colours then travel with the theme
  and animate between light and dark, instead of being read from constants:

  ```dart
  MaterialApp(
    theme: ThemeData(extensions: const [AppColorsTheme.figma]),
    darkTheme: ThemeData(
      extensions: [AppColorsTheme.figma.copyWith(surfacePage: Colors.black)],
    ),
  );
  ```

  `--class-name` and `--file-name` now fall back to the chosen emitter's own
  defaults rather than always to the colour class's.
- **`package:figma_tokens_gen/core.dart`.** The parsers, emitters and naming
  rules without `dart:io`, so the package can be imported where there is no
  filesystem — a Flutter web app, a browser playground, a sandboxed plugin.
  `figma_tokens_gen.dart` is unchanged: it is this library plus
  `TokenConverter`.
- **`--watch` (`-w`).** Regenerates whenever a `.json` file under the input
  path changes, until interrupted. A burst of events from one save is
  collapsed into a single run, and a run that fails — a file saved mid-edit,
  a broken alias — is reported without ending the watch.
- `Naming.memberNameOf`, for an emitter that has already converted the
  category name once and should not pay for it again on every token.

### Changed

- **Generating is around five times faster.** On a 7200-token export,
  emitting fell from 51 ms to 9 ms and the whole parse-and-emit from 44 ms to
  18 ms. Three things paid for that: `Naming.words` is one pass over the code
  units instead of a chain of four regular expressions; the category name is
  converted once per category rather than once per token; and a string
  literal is only escaped when it actually contains something to escape.
  Behaviour is unchanged — including the long-standing rule that a run of
  capitals absorbs the word after it, which is now pinned by a test.
- **Token files are read concurrently** rather than one after another. A token
  export is many small files and the run was dominated by waiting on them.
- **A single document is no longer deep-copied before parsing.** The copy
  exists so merging several documents cannot modify the caller's maps; with
  one document there is nothing to merge, and resolving only reads.
- The progress line says "1 colour", not "1 colours".

## 1.2.1

### Changed

- **A clearer command-line log.** Progress is printed with `✓`, warnings with
  `⚠` and errors with `✗`, paths relative to the working directory, and colour
  when writing to a terminal (`NO_COLOR` is respected). Output piped or written
  to a CI log stays plain text. No change to the generated code or the API.

## 1.2.0

### Added

- **CSS colour functions.** `rgb()`, `rgba()`, `hsl()` and `hsla()` values —
  comma or space-and-slash syntax, percentages, `deg` — are read as colours.
  Tokens Studio writes a translucent colour as `rgba(…)`, and those tokens were
  silently missing from the output.
- **`--check`.** Writes nothing and exits non-zero when the generated file is
  missing or out of date, for a CI step that catches a token change nobody
  regenerated. Whitespace and commas are ignored in the comparison, so a
  `dart format` pass over the output is not drift. Library callers pass
  `checkOnly: true` to `TokenConverter.convert` and read
  `ConversionResult.isStale`.
- **Automated publishing.** Pushing a `vX.Y.Z` tag from `main` publishes to
  pub.dev from GitHub Actions, after checking the tag matches the pubspec
  version and has a CHANGELOG entry.

### Fixed

- **A token declared `color` whose value could not be read vanished without a
  warning.** It is now reported, and `--strict` fails on it. An untyped value
  that is not a colour is still skipped quietly.

## 1.1.2

### Fixed

- **Non-colour tokens were emitted as colours.** A bare hex string is accepted
  without its `#`, so any 3-, 4-, 6- or 8-character value made of hex digits
  parsed as a colour: a font weight of `"700"` became `#770000`, a font size of
  `"1234"` became `#11223344`, and a spacing of `"128"` became `#112288`, each
  landing in the generated file as a `Color`. Tokens Studio writes those values
  as strings. A token that declares a type other than `color` — `$type` or
  `type`, on the token or inherited from a group, and along an alias chain — is
  now left out. A token with no declared type behaves as before.
- **`alpha` on a W3C colour object was ignored.** Figma's variable export writes
  a translucent colour as `{"hex": "#3366CC", "alpha": 0.5, …}`, and the alpha
  was dropped, generating the colour fully opaque. `alpha` is now applied, and
  an sRGB `components` list is read when there is no `hex`.
- **`$themes.json` failed the whole run.** Tokens Studio writes it next to the
  token sets as an array, which is not a token document, so a directory export
  stopped with "Expected a JSON object at the root". It and `$metadata.json`
  are now skipped when reading a directory.
- **A colour at the document root vanished without a warning**, though the
  warning for a root-level token was written for exactly this. A root string
  that is a `#` hex or an alias is now reported.
- **The generated palette class could fail to compile.** Two categories that
  camel-case alike (`Primary` and `primary`) emitted two fields of one name,
  and a category or token whose name holds no letters or digits emitted an
  empty identifier. Fields are now numbered on collision, with a comment, the
  way members already were, and an empty name falls back to `category` or
  `color`.

## 1.1.1

- No change to the published code. CI moved to the shared reusable workflow in
  CtrlAltDevelop/ci-workflows: formatting, `analyze --fatal-infos`, the tests,
  the example, a changelog entry per version, and a pana score with no points
  lost — the same gate across every package here.
- Dependency bounds are explicit ranges rather than carets — a floor that
  resolves on the supported SDK, the next major as the ceiling — so a consumer
  already on an older version in the same major is not forced to move.
- The README carries the pub, pub points, CI and licence badges the other
  packages here carry.

## 1.1.0

### Added

- **Nested token groups**, to any depth. Figma's native Variables export writes
  `color/brand/primary` as three levels of object, and every token below the
  second level was previously dropped without a word — a grouped export
  generated an empty file and the "found no colour tokens" error. The top-level
  key stays the category and the rest becomes the token name, so the member is
  `colorBrandPrimary` and the palette key `brandPrimary`. A flat export is
  unaffected.
- **Alias resolution.** A `{group.token}` value is followed to the token it
  names, which is how a semantic layer points at a primitive one. References
  resolve after all input files are merged, so the target may live in another
  file — the way Tokens Studio splits primitives from semantics. Chains and
  `/`-separated paths work; `TokenParser(resolveAliases: false)` restores the
  old behaviour of treating a reference as an unparseable value.
- **Warnings** for tokens that were understood but skipped: an alias naming
  nothing, an alias cycle, an alias pointing at a group, a token sitting at the
  root outside any category. Previously all of these vanished silently, so a
  typo'd reference looked like a token the designer had never added. Exposed as
  `TokenSet.warnings` / `ConversionResult.warnings`, printed to stderr by the
  CLI even under `--quiet`, and included in the error when nothing generates.
- `--strict`, which exits non-zero if anything was skipped. Intended for CI, so
  a broken reference fails the build instead of quietly shrinking the output.
- `TokenParser.parseDocuments` and `TokenParser.documentOf`, for interpreting
  several documents as one set. `parseDocuments` deep-merges the raw documents
  before resolving, so nested groups combine per key instead of the whole group
  being replaced. `categoriesOf` and `merge` still work, but resolve each
  document alone and so cannot follow an alias across files.

### Fixed

- Colliding member names are now made unique. Flattening nested groups makes
  the collision reachable — `brand/primary` and `brandPrimary` under one
  category both want `colorBrandPrimary` — and two members of one name, or two
  identical keys in a `const` map literal, do not compile. The second gets a
  numeric suffix and a comment in the generated file recording the rename.
- A hex string with a `#` anywhere but the front is no longer accepted: every
  `#` was stripped, so `1#23456` parsed as the colour `123456`.
- A `--material-import` containing a quote, backslash or newline no longer
  breaks the generated import line.

### Changed

- Dropped the meaningless `unused_field` entry from the generated file's
  `ignore_for_file` comment.
- The CLI version is now pinned to `pubspec.yaml` by a test, after it drifted
  in 1.0.0.

## 1.0.0

Targets Dart 3.13 / Flutter 3.47.

### Breaking

- Generated files now import `package:material_ui/material_ui.dart` instead of
  `package:flutter/material.dart`, following the Material widgets moving into
  their own package in Flutter 3.47. Add `material_ui` to the dependencies of
  the project you generate into. Teams still on `package:flutter/material.dart`
  can pass `--material-import package:flutter/material.dart`, or set
  `DartColorsEmitter.materialImport` — see `legacyMaterialImport`.
- The SDK lower bound is now `^3.13.0`.

### Fixed

- Generated palette maps failed to compile when a token name starts with a
  digit: keys are strings, but they were run through the Dart *identifier*
  escaping, so a `500` token emitted `'$500'` — which Dart reads as string
  interpolation. Palette keys now keep the token name as authored, and any `$`,
  `'` or `\` in a name is escaped for the string literal. Numeric scale tokens
  (`gray/500`) are common in Figma exports, so this hit real token sets.
  Constant names are unaffected.
- `--version` reported `0.1.0` regardless of the released version.

### Changed

- Bumped `lints` to `^6.1.0` and the remaining dependencies to current, and
  reformatted with the Dart 3.13 formatter.
- Verified end to end on Flutter 3.47: the generated output analyzes clean with
  `deprecated_member_use` promoted to an error, and works as `ColorScheme` and
  `ThemeData` input in a widget test.

## 0.1.1

- Fixed acronym tokens being mangled: `Naming.words` lower-cased every part, so
  a `BG` token under `background` emitted `backgroundBg` instead of
  `backgroundBG`. Word parts now keep their authored case, and only
  `toSnakeCase` and the leading word of `toLowerCamelCase` lower-case
  explicitly.

## 0.1.0

Initial release.

- CLI (`dart run figma_tokens_gen`) with configurable input, output, class
  names, file name and palette emission.
- Parses DTCG (`$value`), legacy (`value`) and bare token value shapes.
- Accepts `#RGB`, `#RGBA`, `#RRGGBB`, `#RRGGBBAA`, `{"hex": …}` with optional
  `a`, and `{"r","g","b","a"}` channels in 0–1 or 0–255 form.
- Merges multiple token files in sorted path order for deterministic output.
- Skips non-colour tokens and plugin metadata keys.
- Escapes Dart reserved words and identifiers starting with a digit.
- Generated output carries no timestamp, so unchanged tokens produce no diff.
- Library API — `TokenParser`, `DartColorsEmitter`, `TokenConverter` — with a
  `TokenEmitter` interface for custom back-ends.
