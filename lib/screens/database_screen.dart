import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';

class DatabaseScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final void Function(String prompt) onSendToAgent;

  const DatabaseScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onSendToAgent,
  });

  @override
  State<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends State<DatabaseScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final TextEditingController _dbPathCtrl = TextEditingController();
  final TextEditingController _sqlCtrl = TextEditingController(
    text: "SELECT name, sql FROM sqlite_master WHERE type='table';",
  );
  final TextEditingController _jsonInputCtrl = TextEditingController(
    text: '{"app":"101 HUB IDE","version":3,"features":["Code","Cyber","Root","PRoot"]}',
  );
  final TextEditingController _regexPatternCtrl = TextEditingController(text: r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b');
  final TextEditingController _regexTextCtrl = TextEditingController(
    text: 'Contact admin@101hub.dev or support@blackdemon.io for testing.',
  );

  String _sqlOut = '';
  String _jsonOut = '';
  String _regexOut = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _dbPathCtrl.text = p.join(widget.projectDir, 'workspace.db');
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _runSql() async {
    final db = _dbPathCtrl.text.trim();
    final sql = _sqlCtrl.text.trim();
    if (db.isEmpty || sql.isEmpty) return;
    setState(() => _busy = true);
    final b64Sql = base64Encode(utf8.encode(sql));
    final b64Db = base64Encode(utf8.encode(db));
    // Works with sqlite3 binary OR python3 built-in sqlite3 module!
    final cmd = '''
if command -v sqlite3 >/dev/null 2>&1; then
  printf '%s' '$b64Sql' | base64 -d | sqlite3 -header -column "$db"
elif command -v python3 >/dev/null 2>&1; then
  python3 -c "import base64, sqlite3, json; db=base64.b64decode('$b64Db').decode(); sql=base64.b64decode('$b64Sql').decode(); con=sqlite3.connect(db); cur=con.cursor(); cur.execute(sql); rows=cur.fetchall(); cols=[d[0] for d in cur.description] if cur.description else []; con.commit(); print(json.dumps({'columns': cols, 'rows': rows}, indent=2, ensure_ascii=False))"
else
  echo "Install sqlite3 or python3 in Environments tab to execute SQL queries."
  exit 127
fi
''';
    final res = await ShellService.exec(
      command: cmd,
      workingDir: widget.projectDir,
      config: widget.shellConfig,
    );
    if (!mounted) return;
    setState(() {
      _sqlOut = res.combinedOutput;
      _busy = false;
    });
  }

  void _runJsonOp(String op) {
    try {
      final decoded = jsonDecode(_jsonInputCtrl.text);
      if (op == 'pretty') {
        setState(() => _jsonOut = const JsonEncoder.withIndent('  ').convert(decoded));
      } else if (op == 'minify') {
        setState(() => _jsonOut = jsonEncode(decoded));
      } else if (op == 'csv' && decoded is List && decoded.isNotEmpty && decoded.first is Map) {
        final keys = (decoded.first as Map).keys.map((e) => e.toString()).toList();
        final sb = StringBuffer(keys.join(','))..writeln();
        for (final row in decoded) {
          final m = row as Map;
          sb.writeln(keys.map((k) => '"${(m[k] ?? '').toString().replaceAll('"', '""')}"').join(','));
        }
        setState(() => _jsonOut = sb.toString());
      } else if (op == 'dart' && decoded is Map<String, dynamic>) {
        final sb = StringBuffer('class GeneratedModel {\n');
        decoded.forEach((k, v) {
          final type = v is int ? 'int' : (v is double ? 'double' : (v is bool ? 'bool' : (v is List ? 'List<dynamic>' : 'String')));
          sb.writeln('  final $type $k;');
        });
        sb.writeln('}');
        setState(() => _jsonOut = sb.toString());
      } else {
        setState(() => _jsonOut = const JsonEncoder.withIndent('  ').convert(decoded));
      }
    } catch (e) {
      setState(() => _jsonOut = 'JSON Error: $e');
    }
  }

  void _runRegexTest() {
    try {
      final rx = RegExp(_regexPatternCtrl.text, multiLine: true);
      final matches = rx.allMatches(_regexTextCtrl.text).toList();
      final sb = StringBuffer('Matches found: ${matches.length}\n\n');
      for (int i = 0; i < matches.length; i++) {
        final m = matches[i];
        sb.writeln('#${i + 1} [${m.start}..${m.end}]: "${m.group(0)}"');
      }
      setState(() => _regexOut = sb.toString());
    } catch (e) {
      setState(() => _regexOut = 'Regex Error: $e');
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
            title: s.tabDatabase,
            subtitle: s.t('محرر SQLite و SQL • منسق JSON/CSV ومولد النماذج • مختبر Regex', 'SQLite Query Runner • JSON/CSV & Model Generator • Live Regex Tester'),
            icon: Icons.storage,
            palette: pal,
          ),
        ),
        TabBar(
          controller: _tabs,
          indicatorColor: pal.accent,
          labelColor: pal.accent,
          tabs: const [
            Tab(text: 'SQLite & SQL'),
            Tab(text: 'JSON / CSV / Model'),
            Tab(text: 'Regex Lab'),
          ],
        ),
        if (_busy) LinearProgressIndicator(minHeight: 2, color: pal.accent),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _buildSqlTab(s, pal),
              _buildJsonTab(s, pal),
              _buildRegexTab(s, pal),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSqlTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _dbPathCtrl,
                  decoration: const InputDecoration(labelText: 'SQLite Database File Path', isDense: true),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.folder_open),
                onPressed: () async {
                  final res = await FilePicker.platform.pickFiles();
                  if (res != null && res.files.single.path != null) {
                    setState(() => _dbPathCtrl.text = res.files.single.path!);
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _sqlCtrl,
            maxLines: 3,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
            decoration: const InputDecoration(labelText: 'SQL Query'),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _runSql,
              icon: const Icon(Icons.play_arrow, size: 17),
              label: Text(s.t('تنفيذ SQL', 'Run SQL')),
            ),
            OutlinedButton.icon(
              onPressed: () => widget.onSendToAgent(
                s.t('اكتب استعلامات SQL أو صمم مخطط قاعدة بيانات لـ:\n${_sqlCtrl.text}', 'Write SQL queries or design schema for:\n${_sqlCtrl.text}'),
              ),
              icon: const Icon(Icons.auto_awesome, size: 16),
              label: Text(s.t('توليد SQL بالوكيل', 'AI SQL')),
            ),
          ],
        ),
        if (_sqlOut.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(_sqlOut, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildJsonTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _jsonInputCtrl,
            maxLines: 5,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(labelText: 'JSON Input'),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: () => _runJsonOp('pretty'), child: const Text('Prettify')),
            OutlinedButton(onPressed: () => _runJsonOp('minify'), child: const Text('Minify')),
            OutlinedButton(onPressed: () => _runJsonOp('csv'), child: const Text('JSON -> CSV')),
            OutlinedButton(onPressed: () => _runJsonOp('dart'), child: const Text('JSON -> Dart Class')),
          ],
        ),
        if (_jsonOut.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(_jsonOut, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRegexTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _regexPatternCtrl,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
            decoration: const InputDecoration(labelText: 'Regular Expression Pattern', isDense: true),
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _regexTextCtrl,
            maxLines: 4,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(labelText: 'Test String'),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _runRegexTest,
          icon: const Icon(Icons.search),
          label: Text(s.t('اختبار المطابقة', 'Test Regex')),
        ),
        if (_regexOut.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.border),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(_regexOut, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ],
      ],
    );
  }
}
