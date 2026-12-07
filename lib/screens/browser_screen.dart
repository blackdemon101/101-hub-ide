import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';
import '../l10n/app_strings.dart';
import '../theme/ide_theme.dart';

class BrowserScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final void Function(String prompt) onSendToAgent;
  final String? pendingHtml;
  final VoidCallback onClearPendingHtml;

  const BrowserScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.onSendToAgent,
    this.pendingHtml,
    required this.onClearPendingHtml,
  });

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final TextEditingController _urlCtrl = TextEditingController(text: 'https://example.com');
  final TextEditingController _jsCtrl = TextEditingController(text: 'document.title + " | Links: " + document.links.length');
  late final WebViewController _webController;
  bool _inspectorMode = false;
  bool _showJsConsole = false;
  bool _loading = false;
  String _inspectReport = '';
  String _jsResult = '';

  @override
  void initState() {
    super.initState();
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) => setState(() {
            _loading = true;
            _urlCtrl.text = url;
          }),
          onPageFinished: (_) => setState(() => _loading = false),
        ),
      )
      ..loadRequest(Uri.parse(_urlCtrl.text));
  }

  @override
  void didUpdateWidget(covariant BrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingHtml != null &&
        widget.pendingHtml!.isNotEmpty &&
        widget.pendingHtml != oldWidget.pendingHtml) {
      setState(() => _inspectorMode = false);
      _webController.loadHtmlString(widget.pendingHtml!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onClearPendingHtml();
      });
    }
  }

  Future<void> _navigateOrInspect([String? overrideUrl]) async {
    var raw = (overrideUrl ?? _urlCtrl.text).trim();
    if (raw.isEmpty) return;
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://$raw';
    }
    _urlCtrl.text = raw;

    if (_inspectorMode) {
      setState(() {
        _loading = true;
        _inspectReport = '';
      });
      try {
        final sw = Stopwatch()..start();
        final resp = await http.get(Uri.parse(raw), headers: {
          'User-Agent': '101-HUB-IDE/3.0',
        }).timeout(const Duration(seconds: 25));
        sw.stop();
        final body = utf8.decode(resp.bodyBytes, allowMalformed: true);
        final links = RegExp('href=["\']([^"\']+)["\']', caseSensitive: false)
            .allMatches(body)
            .map((m) => m.group(1) ?? '')
            .toSet()
            .take(60)
            .join('\n');

        final buf = StringBuffer()
          ..writeln('URL: $raw')
          ..writeln('Status: ${resp.statusCode} (${sw.elapsedMilliseconds} ms)')
          ..writeln('\n--- Headers ---');
        resp.headers.forEach((k, v) => buf.writeln('$k: $v'));
        buf
          ..writeln('\n--- Extracted Links (top 60) ---')
          ..writeln(links.isEmpty ? '(none)' : links)
          ..writeln('\n--- HTML Source (first 10000 chars) ---')
          ..writeln(body.length > 10000 ? body.substring(0, 10000) : body);

        if (mounted) setState(() => _inspectReport = buf.toString());
      } catch (e) {
        if (mounted) setState(() => _inspectReport = 'Error: $e');
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    } else {
      await _webController.loadRequest(Uri.parse(raw));
    }
  }

  Future<void> _evalJs() async {
    try {
      final res = await _webController.runJavaScriptReturningResult(_jsCtrl.text);
      setState(() => _jsResult = res.toString());
    } catch (e) {
      setState(() => _jsResult = 'JS Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, size: 20),
                onPressed: () => _webController.goBack(),
              ),
              IconButton(
                icon: const Icon(Icons.refresh, size: 20),
                onPressed: () => _navigateOrInspect(),
              ),
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _urlCtrl,
                    onSubmitted: (_) => _navigateOrInspect(),
                    decoration: const InputDecoration(
                      hintText: 'https://...',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              FilterChip(
                label: Text(_inspectorMode ? s.inspectorTab : s.browserTab, style: const TextStyle(fontSize: 11)),
                selected: _inspectorMode,
                onSelected: (v) {
                  setState(() => _inspectorMode = v);
                  if (v && _inspectReport.isEmpty) _navigateOrInspect();
                },
              ),
              IconButton(
                tooltip: 'JS DevTools Console',
                icon: Icon(Icons.code, size: 19, color: _showJsConsole ? pal.accent : Colors.white70),
                onPressed: () => setState(() => _showJsConsole = !_showJsConsole),
              ),
              IconButton(
                tooltip: s.analyzeWithAgent,
                icon: Icon(Icons.auto_awesome, color: pal.accent),
                onPressed: () {
                  widget.onSendToAgent(
                    s.t(
                      'افحص الرابط التالي وحلل محتواه وبنيته وأمانه: ${_urlCtrl.text.trim()}',
                      'Inspect this URL and analyze its content, structure, and security: ${_urlCtrl.text.trim()}',
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              'http://127.0.0.1:8080',
              'http://127.0.0.1:3000',
              'http://127.0.0.1:5000',
              'https://example.com',
            ]
                .map((u) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(u, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
                        onPressed: () => _navigateOrInspect(u),
                      ),
                    ))
                .toList(),
          ),
        ),
        if (_showJsConsole)
          Container(
            padding: const EdgeInsets.all(8),
            color: pal.surface,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _jsCtrl,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                          decoration: const InputDecoration(hintText: 'Run JS in page...', isDense: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(onPressed: _evalJs, child: const Text('Eval')),
                    ],
                  ),
                  if (_jsResult.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: SelectableText(
                        '> $_jsResult',
                        style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: pal.accent),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (_loading) LinearProgressIndicator(minHeight: 2, color: pal.accent),
        Expanded(
          child: _inspectorMode
              ? Container(
                  color: Colors.black,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: SelectableText(
                        _inspectReport.isEmpty ? 'Tap refresh to inspect URL' : _inspectReport,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ),
                  ),
                )
              : WebViewWidget(controller: _webController),
        ),
      ],
    );
  }
}
