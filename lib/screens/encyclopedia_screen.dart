import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_strings.dart';
import '../theme/ide_theme.dart';

class CodeSnippetItem {
  final String category;
  final String titleAr;
  final String titleEn;
  final String filename;
  final String code;

  const CodeSnippetItem({
    required this.category,
    required this.titleAr,
    required this.titleEn,
    required this.filename,
    required this.code,
  });
}

class EncyclopediaScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final VoidCallback onFilesChanged;
  final void Function(String command) onRunInTerminal;
  final void Function(String prompt) onSendToAgent;

  const EncyclopediaScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.onFilesChanged,
    required this.onRunInTerminal,
    required this.onSendToAgent,
  });

  @override
  State<EncyclopediaScreen> createState() => _EncyclopediaScreenState();
}

class _EncyclopediaScreenState extends State<EncyclopediaScreen> {
  String _search = '';
  String _selectedCat = 'All';

  static const List<CodeSnippetItem> _items = [
    CodeSnippetItem(
      category: 'Python',
      titleAr: 'خادم HTTP/API سريع ببايثون بدون مكتبات خارجية',
      titleEn: 'Zero-Dependency Python JSON API Server',
      filename: 'api_server.py',
      code: '''from http.server import BaseHTTPRequestHandler, HTTPServer
import json

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps({"status": "ok", "ide": "101 HUB IDE"}).encode())

print("Listening on http://127.0.0.1:8080")
HTTPServer(("127.0.0.1", 8080), Handler).serve_forever()
''',
    ),
    CodeSnippetItem(
      category: 'Python',
      titleAr: 'ماسح منافذ متوازي سريع ببايثون',
      titleEn: 'Multithreaded Python TCP Port Scanner',
      filename: 'port_scanner.py',
      code: '''import socket, concurrent.futures

target = "127.0.0.1"
ports = [21, 22, 80, 443, 3306, 5432, 8080]

def check(p):
    with socket.socket() as s:
        s.settimeout(0.6)
        if s.connect_ex((target, p)) == 0:
            return p
    return None

with concurrent.futures.ThreadPoolExecutor(max_workers=50) as ex:
    open_ports = [p for p in ex.map(check, ports) if p]
print("Open ports:", open_ports)
''',
    ),
    CodeSnippetItem(
      category: 'Web & HTML',
      titleAr: 'لوحة تحكم ويب حديثة جاهزة للمعاينة الحية',
      titleEn: 'Modern Cyber Dashboard HTML5 Template',
      filename: 'dashboard.html',
      code: '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>101 HUB App</title>
<style>
  body { margin:0; background:#05060a; color:#fff; font-family:system-ui; display:grid; place-items:center; min-height:100vh; }
  .card { background:#0d1017; border:1px solid #242b3d; border-radius:16px; padding:28px; max-width:420px; text-align:center; }
  h1 { color:#00f0ff; margin:0 0 8px; }
</style>
</head>
<body>
  <div class="card">
    <h1>101 HUB IDE</h1>
    <p>Built and previewed live on Android.</p>
  </div>
</body>
</html>
''',
    ),
    CodeSnippetItem(
      category: 'Node.js',
      titleAr: 'خادم Express/HTTP خفيف بـ Node.js',
      titleEn: 'Node.js Lightweight REST Server',
      filename: 'server.js',
      code: '''const http = require('http');
const server = http.createServer((req, res) => {
  res.writeHead(200, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ ok: true, path: req.url, engine: '101 HUB IDE' }));
});
server.listen(3000, () => console.log('Server running on :3000'));
''',
    ),
    CodeSnippetItem(
      category: 'C / C++',
      titleAr: 'برنامج C++ عالي الأداء',
      titleEn: 'Modern C++20 Starter',
      filename: 'app.cpp',
      code: '''#include <iostream>
#include <vector>
int main() {
    std::vector<int> v{1, 0, 1};
    for (int x : v) std::cout << x;
    std::cout << " HUB IDE C++ Ready\\n";
    return 0;
}
''',
    ),
    CodeSnippetItem(
      category: 'Rust',
      titleAr: 'برنامج Rust سريع',
      titleEn: 'Rust CLI Starter',
      filename: 'main.rs',
      code: '''fn main() {
    println!("101 HUB IDE - Rust Toolchain Active!");
}
''',
    ),
    CodeSnippetItem(
      category: 'Go',
      titleAr: 'خادم ويب بلغة Go',
      titleEn: 'Go HTTP Server',
      filename: 'main.go',
      code: '''package main
import (
    "fmt"
    "net/http"
)
func main() {
    http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
        fmt.Fprintln(w, "101 HUB IDE Go Server")
    })
    fmt.Println("Listening on :8080")
    http.ListenAndServe(":8080", nil)
}
''',
    ),
    CodeSnippetItem(
      category: 'SQL',
      titleAr: 'مخطط SQLite كامل للمستخدمين والسجلات',
      titleEn: 'SQLite Users & Audit Log Schema',
      filename: 'schema.sql',
      code: '''CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT UNIQUE NOT NULL,
  role TEXT DEFAULT 'user',
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);
INSERT OR IGNORE INTO users (username, role) VALUES ('black_demon', 'admin');
SELECT * FROM users;
''',
    ),
    CodeSnippetItem(
      category: 'Docker & DevOps',
      titleAr: 'ملف Dockerfile قياسي لـ Python',
      titleEn: 'Production Python Dockerfile',
      filename: 'Dockerfile',
      code: '''FROM python:3.12-alpine
WORKDIR /app
COPY . .
EXPOSE 8080
CMD ["python3", "api_server.py"]
''',
    ),
    CodeSnippetItem(
      category: 'Bash & Linux',
      titleAr: 'سكربت فحص صحة النظام والشبكة',
      titleEn: 'Linux Health & Network Diagnostic Script',
      filename: 'health_check.sh',
      code: '''#!/bin/sh
echo "=== SYSTEM ==="
uname -a
uptime 2>/dev/null
echo "=== MEMORY ==="
free -m 2>/dev/null || head -n 5 /proc/meminfo
echo "=== STORAGE ==="
df -h .
echo "=== NETWORK ==="
ip addr 2>/dev/null || ifconfig 2>/dev/null
''',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;
    final cats = ['All', ..._items.map((e) => e.category).toSet()];

    final filtered = _items.where((item) {
      if (_selectedCat != 'All' && item.category != _selectedCat) return false;
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return item.titleAr.toLowerCase().contains(q) ||
          item.titleEn.toLowerCase().contains(q) ||
          item.filename.toLowerCase().contains(q) ||
          item.code.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SectionBanner(
            title: s.tabEncyclopedia,
            subtitle: s.t('موسوعة القوالب والأكواد متعددة اللغات: انشئ في المحرر أو شغّل أو عدّل بالذكاء الاصطناعي فورًا', 'Multi-language Templates & Snippets: Save to Workspace, Copy, Run, or Customize with AI'),
            icon: Icons.menu_book_outlined,
            palette: pal,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: TextField(
            decoration: InputDecoration(
              hintText: s.t('ابحث في الموسوعة...', 'Search snippets & templates...'),
              prefixIcon: const Icon(Icons.search, size: 18),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: cats.map((c) {
              final sel = _selectedCat == c;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  selected: sel,
                  label: Text(c, style: const TextStyle(fontSize: 11.5)),
                  onSelected: (_) => setState(() => _selectedCat = c),
                ),
              );
            }).toList(),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: filtered.length,
            itemBuilder: (_, idx) {
              final item = filtered[idx];
              return HubCard(
                palette: pal,
                margin: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusPill(label: item.category, color: pal.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.isAr ? item.titleAr : item.titleEn,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: pal.border),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: SelectableText(
                          item.code,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () async {
                            final outPath = p.join(widget.projectDir, item.filename);
                            await File(outPath).writeAsString(item.code);
                            widget.onFilesChanged();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Saved to ${item.filename}')),
                            );
                          },
                          icon: const Icon(Icons.note_add, size: 16),
                          label: Text(s.t('حفظ بالمشروع (${item.filename})', 'Save ${item.filename}')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: item.code));
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied ${item.filename}')));
                          },
                          icon: const Icon(Icons.copy, size: 16),
                          label: Text(s.t('نسخ', 'Copy')),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => widget.onSendToAgent(
                            s.t('طوّر هذا الكود وخصّصه حسب احتياجي:\n\n${item.code}', 'Expand and customize this template:\n\n${item.code}'),
                          ),
                          icon: Icon(Icons.auto_awesome, size: 16, color: pal.accent),
                          label: Text(s.t('تخصيص بالوكيل', 'AI Customize')),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
