import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:webview_windows/webview_windows.dart';

void main() => runApp(const MyApp());

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _controller = WebviewController();
  bool _initialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    initWebview();
  }

  Future<void> initWebview() async {
    try {
      await _controller.initialize();

      // Prepare local HTML, CSS, and JS into a temporary folder so relative
      // references inside index.html work reliably across run contexts.
      final indexUri = await _materializeWebAssetsToTemp();

      await _controller.loadUrl(indexUri.toString());

      if (mounted) {
        setState(() => _initialized = true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    }
  }

  Future<Uri> _materializeWebAssetsToTemp() async {
    // Create a temp directory and copy required assets preserving structure.
    final tempDir = await Directory.systemTemp.createTemp('my_webview_assets_');
    final webDir = Directory('${tempDir.path}\\web');
    if (!await webDir.exists()) {
      await webDir.create(recursive: true);
    }

    // List of assets declared in pubspec.yaml. Extend this list if you add more files.
    final Map<String, String> files = {
      'assets/web/index.html': 'index.html',
      'assets/web/styles.css': 'styles.css',
      'assets/web/script.js': 'script.js',
    };

    for (final entry in files.entries) {
      final content = await rootBundle.loadString(entry.key);
      final outFile = File('${webDir.path}\\${entry.value}');
      await outFile.writeAsString(content, flush: true);
    }

    // Return the file:// URI to the temp index.html we just wrote.
    final indexFile = File('${webDir.path}\\index.html');
    return indexFile.absolute.uri;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Local HTML Example')),
        body: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    'Failed to load WebView.\n\n$_error\n\n'
                    'If this is a Windows machine, ensure the Microsoft Edge WebView2 runtime is installed.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : _initialized
                ? Webview(_controller)
                : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}
