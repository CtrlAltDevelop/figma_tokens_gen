import 'package:material_ui/material_ui.dart';

import 'src/playground_page.dart';

/// Entry point for the GitHub Pages demo.
void main() => runApp(const DemoApp());

/// A live playground for `figma_tokens_gen`.
class DemoApp extends StatefulWidget {
  /// Creates the demo app.
  const DemoApp({super.key});

  @override
  State<DemoApp> createState() => _DemoAppState();
}

class _DemoAppState extends State<DemoApp> {
  bool _dark = false;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'figma_tokens_gen playground',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF3B5BFF),
      brightness: _dark ? Brightness.dark : Brightness.light,
    ),
    home: Scaffold(
      appBar: AppBar(
        title: const Text('figma_tokens_gen'),
        actions: [
          IconButton(
            tooltip: _dark ? 'Light theme' : 'Dark theme',
            onPressed: () => setState(() => _dark = !_dark),
            icon: Icon(_dark ? Icons.light_mode : Icons.dark_mode),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: const SafeArea(child: PlaygroundPage()),
    ),
  );
}
