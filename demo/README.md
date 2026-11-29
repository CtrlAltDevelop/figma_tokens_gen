# figma_tokens_gen playground

The live demo behind
<https://ctrlaltdevelop.github.io/figma_tokens_gen/>: paste a Figma token
export, see the swatches and the Dart the generator makes of it — constants
or a `ThemeExtension` — on every keystroke.

It runs the package itself in the browser: `TokenParser`, `DartColorsEmitter`
and `ThemeExtensionEmitter` from `package:figma_tokens_gen/core.dart`, the
entrypoint without `dart:io`. Only `TokenConverter`, which reads and writes
files, is missing from it.

```bash
cd demo
flutter run -d chrome
```

This is not the package's pub.dev example (that is [`example/`](../example),
a pure-Dart script), and it is excluded from the published archive.
