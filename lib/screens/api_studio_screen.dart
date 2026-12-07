import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../l10n/app_strings.dart';
import '../theme/ide_theme.dart';

class ApiStudioScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final void Function(String prompt) onSendToAgent;

  const ApiStudioScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.onSendToAgent,
  });

  @override
  State<ApiStudioScreen> createState() => _ApiStudioScreenState();
}

class _ApiStudioScreenState extends State<ApiStudioScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _method = 'GET';
  final TextEditingController _urlCtrl = TextEditingController(text: 'https://jsonplaceholder.typicode.com/todos/1');
  final TextEditingController _headersCtrl = TextEditingController(text: '{\n  "Accept": "application/json"\n}');
  final TextEditingController _bodyCtrl = TextEditingController(text: '');
  final TextEditingController _wsUrlCtrl = TextEditingController(text: 'wss://echo.websocket.events');
  final TextEditingController _wsMsgCtrl = TextEditingController(text: '{"ping": "101 HUB IDE"}');

  bool _loading = false;
  int? _statusCode;
  int _elapsedMs = 0;
  String _respBody = '';
  String _respHeaders = '';

  WebSocket? _ws;
  final List<String> _wsLogs = [];
  bool _wsConnected = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _ws?.close();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _sendHttp() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _statusCode = null;
      _respBody = '';
      _respHeaders = '';
    });

    try {
      final uri = Uri.parse(url.startsWith('http') ? url : 'https://$url');
      final req = http.Request(_method, uri);
      try {
        final hdrs = jsonDecode(_headersCtrl.text.trim());
        if (hdrs is Map) {
          hdrs.forEach((k, v) => req.headers[k.toString()] = v.toString());
        }
      } catch (_) {}
      if (_method != 'GET' && _method != 'HEAD' && _bodyCtrl.text.isNotEmpty) {
        req.body = _bodyCtrl.text;
        req.headers.putIfAbsent('Content-Type', () => 'application/json');
      }

      final sw = Stopwatch()..start();
      final streamed = await req.send().timeout(const Duration(seconds: 30));
      final bytes = await streamed.stream.toBytes();
      sw.stop();

      var text = utf8.decode(bytes, allowMalformed: true);
      try {
        final decoded = jsonDecode(text);
        text = const JsonEncoder.withIndent('  ').convert(decoded);
      } catch (_) {}

      final hdrBuf = StringBuffer();
      streamed.headers.forEach((k, v) => hdrBuf.writeln('$k: $v'));

      if (mounted) {
        setState(() {
          _statusCode = streamed.statusCode;
          _elapsedMs = sw.elapsedMilliseconds;
          _respBody = text;
          _respHeaders = hdrBuf.toString();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _respBody = 'Request Error:\n$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _generateCurl() {
    final buf = StringBuffer('curl -X $_method "${_urlCtrl.text.trim()}"');
    try {
      final hdrs = jsonDecode(_headersCtrl.text.trim());
      if (hdrs is Map) {
        hdrs.forEach((k, v) => buf.write(' -H "$k: $v"'));
      }
    } catch (_) {}
    if (_method != 'GET' && _bodyCtrl.text.isNotEmpty) {
      buf.write(" -d '${_bodyCtrl.text.replaceAll("'", "'\\''")}'");
    }
    return buf.toString();
  }

  Future<void> _toggleWebSocket() async {
    if (_wsConnected) {
      await _ws?.close();
      setState(() {
        _wsConnected = false;
        _wsLogs.add('[Disconnected]');
      });
      return;
    }
    try {
      setState(() => _wsLogs.add('[Connecting to ${_wsUrlCtrl.text.trim()}...]'));
      final socket = await WebSocket.connect(_wsUrlCtrl.text.trim()).timeout(const Duration(seconds: 12));
      _ws = socket;
      setState(() {
        _wsConnected = true;
        _wsLogs.add('[Connected]');
      });
      socket.listen(
        (data) {
          if (mounted) setState(() => _wsLogs.add('<< $data'));
        },
        onDone: () {
          if (mounted) {
            setState(() {
              _wsConnected = false;
              _wsLogs.add('[Closed]');
            });
          }
        },
        onError: (e) {
          if (mounted) {
            setState(() {
              _wsConnected = false;
              _wsLogs.add('[Error: $e]');
            });
          }
        },
      );
    } catch (e) {
      if (mounted) setState(() => _wsLogs.add('[Connection Failed: $e]'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SectionBanner(
            title: s.tabApiStudio,
            subtitle: s.t('اختبار REST APIs و GraphQL و WebSockets مع تصدير cURL وتحليل الذكاء الاصطناعي', 'REST, GraphQL & Live WebSocket Studio with cURL Codegen & AI Helper'),
            icon: Icons.api,
            palette: pal,
          ),
        ),
        TabBar(
          controller: _tabs,
          indicatorColor: pal.accent,
          labelColor: pal.accent,
          tabs: const [
            Tab(text: 'HTTP / REST / GraphQL'),
            Tab(text: 'WebSocket Live'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _buildHttpTab(s, pal),
              _buildWsTab(s, pal),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHttpTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              DropdownButton<String>(
                value: _method,
                dropdownColor: pal.surfaceAlt,
                items: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS']
                    .map((m) => DropdownMenuItem(value: m, child: Text(m, style: TextStyle(fontWeight: FontWeight.bold, color: pal.accent))))
                    .toList(),
                onChanged: (v) => setState(() => _method = v ?? 'GET'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _urlCtrl,
                  decoration: const InputDecoration(hintText: 'https://api.example.com/v1/...', isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _loading ? null : _sendHttp,
                child: Text(s.t('إرسال', 'Send')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _headersCtrl,
            maxLines: 3,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(labelText: 'Headers (JSON)', isDense: true),
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _bodyCtrl,
            maxLines: 3,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(labelText: 'Request Body (JSON / Raw)', isDense: true),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                final c = _generateCurl();
                Clipboard.setData(ClipboardData(text: c));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied cURL:\n$c')));
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy cURL'),
            ),
            OutlinedButton.icon(
              onPressed: () => widget.onSendToAgent(
                s.t(
                  'أنشئ كود عميل Python و Dart و TypeScript لهذا الـ API وحلّل الاستجابة:\nURL: ${_urlCtrl.text}\nMethod: $_method\nResponse:\n$_respBody',
                  'Generate Python/Dart/TS client code for this API and explain the response:\nURL: ${_urlCtrl.text}\nMethod: $_method\nResponse:\n$_respBody',
                ),
              ),
              icon: const Icon(Icons.auto_awesome, size: 16),
              label: Text(s.t('توليد كود بالوكيل', 'AI Codegen')),
            ),
          ],
        ),
        if (_loading) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(color: pal.accent),
        ],
        if (_statusCode != null || _respBody.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if (_statusCode != null)
                StatusPill(
                  label: 'HTTP $_statusCode • $_elapsedMs ms',
                  color: (_statusCode! >= 200 && _statusCode! < 300) ? pal.success : pal.warning,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                '$_respBody\n\n--- Response Headers ---\n$_respHeaders',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildWsTab(S s, IdePalette pal) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _wsUrlCtrl,
                    decoration: const InputDecoration(labelText: 'WebSocket URL (ws:// or wss://)', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _wsConnected ? pal.danger : pal.accent),
                  onPressed: _toggleWebSocket,
                  child: Text(_wsConnected ? 'Disconnect' : 'Connect'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _wsMsgCtrl,
                    decoration: const InputDecoration(labelText: 'Frame Payload', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: !_wsConnected
                      ? null
                      : () {
                          final txt = _wsMsgCtrl.text;
                          _ws?.add(txt);
                          setState(() => _wsLogs.add('>> $txt'));
                        },
                  child: const Text('Send'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.border),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: ListView.builder(
                  itemCount: _wsLogs.length,
                  itemBuilder: (_, i) => SelectableText(
                    _wsLogs[i],
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: _wsLogs[i].startsWith('>>')
                          ? pal.accent
                          : (_wsLogs[i].startsWith('<<') ? pal.success : Colors.white60),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
