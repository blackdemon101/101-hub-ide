import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/code_runner.dart';
import '../theme/ide_theme.dart';

class SyntaxHighlightController extends TextEditingController {
  String extension;
  SyntaxHighlightController({super.text, this.extension = '.py'});

  static final RegExp _tokenRegex = RegExp(
    r'(#.*$|//.*$|/\*[\s\S]*?\*/|' // comments
    r'"(?:\\.|[^"\\])*"|' // double-quoted strings
    r"'(?:\\.|[^'\\])*'|" // single-quoted strings
    r'\b(?:def|class|import|from|export|const|let|var|final|void|int|double|String|bool|if|else|elif|for|while|switch|case|break|continue|return|async|await|try|catch|except|finally|throw|raise|function|fn|pub|struct|enum|impl|package|public|private|static|override|extends|implements|true|false|null|None|self|this|SELECT|FROM|WHERE|INSERT|UPDATE|DELETE|CREATE|TABLE)\b|' // keywords
    r'\b\d+(?:\.\d+)?\b)', // numbers
    multiLine: true,
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final textVal = text;
    if (textVal.length > 25000) {
      return TextSpan(style: style, text: textVal);
    }

    final spans = <TextSpan>[];
    int lastEnd = 0;

    for (final m in _tokenRegex.allMatches(textVal)) {
      if (m.start > lastEnd) {
        spans.add(TextSpan(text: textVal.substring(lastEnd, m.start)));
      }
      final token = m.group(0)!;
      Color color = Colors.white;
      FontWeight weight = FontWeight.normal;

      if (token.startsWith('#') || token.startsWith('//') || token.startsWith('/*')) {
        color = const Color(0xFF6A9955);
      } else if (token.startsWith('"') || token.startsWith("'")) {
        color = const Color(0xFFCE9178);
      } else if (RegExp(r'^\d').hasMatch(token)) {
        color = const Color(0xFFB5CEA8);
      } else {
        color = const Color(0xFF569CD6);
        weight = FontWeight.w600;
      }

      spans.add(TextSpan(text: token, style: TextStyle(color: color, fontWeight: weight)));
      lastEnd = m.end;
    }

    if (lastEnd < textVal.length) {
      spans.add(TextSpan(text: textVal.substring(lastEnd)));
    }

    return TextSpan(style: style, children: spans);
  }
}

class EditorScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final ValueChanged<String> onProjectDirChanged;
  final void Function(String prompt) onSendToAgent;
  final void Function(String html, String title) onOpenHtmlPreview;
  final int refreshToken;

  const EditorScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onProjectDirChanged,
    required this.onSendToAgent,
    required this.onOpenHtmlPreview,
    required this.refreshToken,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  List<FileSystemEntity> _entities = [];
  String _currentDir = '';
  final List<String> _openFiles = [];
  String? _activeFile;
  final Map<String, SyntaxHighlightController> _controllers = {};
  final Set<String> _dirtyFiles = {};
  bool _showExplorer = true;
  bool _showSearch = false;
  bool _showMdPreview = false;
  bool _showExtraBar = true;
  double _fontSize = 13.5;
  bool _runningCode = false;
  String? _runOutput;
  int? _runExitCode;
  final TextEditingController _findCtrl = TextEditingController();
  final TextEditingController _replaceCtrl = TextEditingController();
  final TextEditingController _runArgsCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentDir = widget.projectDir;
    _loadDir();
  }

  @override
  void didUpdateWidget(covariant EditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectDir != widget.projectDir) {
      _currentDir = widget.projectDir;
      _loadDir();
    } else if (oldWidget.refreshToken != widget.refreshToken) {
      _loadDir();
      if (_activeFile != null && File(_activeFile!).existsSync() && !_dirtyFiles.contains(_activeFile)) {
        _reloadFile(_activeFile!);
      }
    }
  }

  Future<void> _loadDir() async {
    final dir = Directory(_currentDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final items = await dir.list(recursive: false).toList();
    items.sort((a, b) {
      final aDir = a is Directory;
      final bDir = b is Directory;
      if (aDir != bDir) return aDir ? -1 : 1;
      return p.basename(a.path).toLowerCase().compareTo(p.basename(b.path).toLowerCase());
    });
    if (mounted) setState(() => _entities = items);
  }

  Future<void> _pickProjectFolder() async {
    await Permission.manageExternalStorage.request();
    await Permission.storage.request();
    final selected = await FilePicker.platform.getDirectoryPath();
    if (selected != null && selected.isNotEmpty) {
      widget.onProjectDirChanged(selected);
    }
  }

  Future<void> _openFile(String path) async {
    if (!_controllers.containsKey(path)) {
      try {
        final content = await File(path).readAsString();
        final ctrl = SyntaxHighlightController(
          text: content,
          extension: p.extension(path).toLowerCase(),
        );
        ctrl.addListener(() {
          if (!_dirtyFiles.contains(path)) {
            setState(() => _dirtyFiles.add(path));
          } else {
            setState(() {});
          }
        });
        _controllers[path] = ctrl;
        _openFiles.add(path);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cannot open file as UTF-8 text: $e')),
        );
        return;
      }
    }
    setState(() {
      _activeFile = path;
      _showMdPreview = false;
      if (MediaQuery.of(context).size.width < 650) {
        _showExplorer = false;
      }
    });
  }

  Future<void> _reloadFile(String path) async {
    try {
      final content = await File(path).readAsString();
      _controllers[path]?.text = content;
      setState(() => _dirtyFiles.remove(path));
    } catch (_) {}
  }

  Future<void> _saveActiveFile() async {
    final path = _activeFile;
    if (path == null) return;
    final ctrl = _controllers[path];
    if (ctrl == null) return;
    await File(path).writeAsString(ctrl.text);
    setState(() => _dirtyFiles.remove(path));
  }

  void _formatActiveJson() {
    final path = _activeFile;
    if (path == null) return;
    final ctrl = _controllers[path];
    if (ctrl == null) return;
    try {
      final decoded = jsonDecode(ctrl.text);
      ctrl.text = const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('JSON Error: $e')));
    }
  }

  void _insertSymbol(String sym) {
    final path = _activeFile;
    if (path == null) return;
    final ctrl = _controllers[path];
    if (ctrl == null) return;
    final sel = ctrl.selection;
    final insert = sym == 'TAB' ? '  ' : sym;
    if (!sel.isValid) {
      ctrl.text += insert;
      return;
    }
    final newText = ctrl.text.replaceRange(sel.start, sel.end, insert);
    ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: sel.start + insert.length),
    );
  }

  Future<void> _runActiveFile() async {
    final path = _activeFile;
    if (path == null || _runningCode) return;
    await _saveActiveFile();
    setState(() {
      _runningCode = true;
      _runOutput = widget.s.t('جاري التشغيل...', 'Running...');
      _runExitCode = null;
    });

    final res = await CodeRunner.runFile(
      filePath: path,
      projectDir: widget.projectDir,
      shellConfig: widget.shellConfig,
      extraArgs: _runArgsCtrl.text,
    );

    if (!mounted) return;
    setState(() {
      _runningCode = false;
      _runOutput = res.output;
      _runExitCode = res.exitCode;
    });

    if (res.isWebPreview && res.htmlContent != null) {
      widget.onOpenHtmlPreview(res.htmlContent!, res.previewTitle ?? 'Preview');
    }
  }

  Future<void> _createFromTemplate(String filename, String content) async {
    final targetPath = p.join(_currentDir, filename);
    final f = File(targetPath);
    await f.parent.create(recursive: true);
    await f.writeAsString(content);
    await _loadDir();
    await _openFile(targetPath);
  }

  Future<void> _createNewItem({required bool isFolder}) async {
    final s = widget.s;
    final nameCtrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isFolder ? s.newFolder : s.newFile),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isFolder ? s.newFolder : 'app.py / index.html / main.rs / Main.java',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()), child: Text(s.create)),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final targetPath = p.join(_currentDir, name);
    if (isFolder) {
      await Directory(targetPath).create(recursive: true);
    } else {
      final f = File(targetPath);
      await f.parent.create(recursive: true);
      await f.writeAsString('');
      await _openFile(targetPath);
    }
    await _loadDir();
  }

  Future<void> _renameEntity(FileSystemEntity entity) async {
    final s = widget.s;
    final nameCtrl = TextEditingController(text: p.basename(entity.path));
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('إعادة تسمية', 'Rename')),
        content: TextField(controller: nameCtrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()), child: Text(s.save)),
        ],
      ),
    );
    if (newName == null || newName.isEmpty) return;
    final newPath = p.join(p.dirname(entity.path), newName);
    await entity.rename(newPath);
    if (_controllers.containsKey(entity.path)) {
      final c = _controllers.remove(entity.path)!;
      c.extension = p.extension(newPath).toLowerCase();
      _controllers[newPath] = c;
      final idx = _openFiles.indexOf(entity.path);
      if (idx >= 0) _openFiles[idx] = newPath;
      if (_activeFile == entity.path) _activeFile = newPath;
    }
    await _loadDir();
  }

  Future<void> _deleteEntity(FileSystemEntity entity) async {
    final s = widget.s;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.delete),
        content: Text('${s.delete} ${p.basename(entity.path)}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.delete)),
        ],
      ),
    );
    if (ok != true) return;
    if (entity is Directory) {
      await entity.delete(recursive: true);
    } else if (entity is File) {
      await entity.delete();
      _openFiles.remove(entity.path);
      _controllers.remove(entity.path)?.dispose();
      if (_activeFile == entity.path) {
        _activeFile = _openFiles.isNotEmpty ? _openFiles.last : null;
      }
    }
    await _loadDir();
  }

  void _replaceAllInActive() {
    final path = _activeFile;
    if (path == null || _findCtrl.text.isEmpty) return;
    final ctrl = _controllers[path]!;
    ctrl.text = ctrl.text.replaceAll(_findCtrl.text, _replaceCtrl.text);
  }

  IconData _fileIcon(String name) {
    final ext = p.extension(name).toLowerCase();
    switch (ext) {
      case '.py':
        return Icons.code;
      case '.js':
      case '.ts':
      case '.html':
      case '.css':
        return Icons.web;
      case '.json':
      case '.yaml':
      case '.yml':
        return Icons.data_object;
      case '.sh':
      case '.bash':
        return Icons.terminal;
      case '.md':
        return Icons.article_outlined;
      case '.apk':
        return Icons.android;
      default:
        return Icons.description_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    final explorerWidget = Container(
      width: 245,
      color: pal.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    p.basename(_currentDir),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: pal.accent),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: s.changeProjectFolder,
                  icon: const Icon(Icons.folder_open, size: 18),
                  onPressed: _pickProjectFolder,
                ),
                IconButton(
                  tooltip: s.newFile,
                  icon: const Icon(Icons.note_add_outlined, size: 18),
                  onPressed: () => _createNewItem(isFolder: false),
                ),
                IconButton(
                  tooltip: s.newFolder,
                  icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                  onPressed: () => _createNewItem(isFolder: true),
                ),
              ],
            ),
          ),
          if (_currentDir != widget.projectDir && p.isWithin(widget.projectDir, _currentDir))
            ListTile(
              dense: true,
              leading: const Icon(Icons.arrow_upward, size: 16),
              title: const Text('..', style: TextStyle(fontSize: 12)),
              onTap: () {
                _currentDir = p.dirname(_currentDir);
                _loadDir();
              },
            ),
          Divider(height: 1, color: pal.border),
          Expanded(
            child: _entities.isEmpty
                ? Center(child: Text(s.emptyFolder, style: const TextStyle(fontSize: 12, color: Colors.white54)))
                : ListView.builder(
                    itemCount: _entities.length,
                    itemBuilder: (context, i) {
                      final ent = _entities[i];
                      final isDir = ent is Directory;
                      final name = p.basename(ent.path);
                      return ListTile(
                        dense: true,
                        selected: ent.path == _activeFile,
                        selectedTileColor: pal.surfaceAlt,
                        leading: Icon(
                          isDir ? Icons.folder : _fileIcon(name),
                          size: 18,
                          color: isDir ? pal.warning : Colors.white70,
                        ),
                        title: Text(name, style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis),
                        trailing: PopupMenuButton<String>(
                          icon: const Icon(Icons.more_vert, size: 16),
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'rename', child: Text(s.t('إعادة تسمية', 'Rename'))),
                            if (!isDir) PopupMenuItem(value: 'duplicate', child: Text(s.t('نسخ الملف', 'Duplicate'))),
                            PopupMenuItem(value: 'delete', child: Text(s.delete)),
                          ],
                          onSelected: (act) async {
                            if (act == 'rename') await _renameEntity(ent);
                            if (act == 'duplicate' && ent is File) {
                              final copyPath = p.join(p.dirname(ent.path), 'copy_${p.basename(ent.path)}');
                              await ent.copy(copyPath);
                              await _loadDir();
                            }
                            if (act == 'delete') await _deleteEntity(ent);
                          },
                        ),
                        onTap: () {
                          if (isDir) {
                            _currentDir = ent.path;
                            _loadDir();
                          } else {
                            _openFile(ent.path);
                          }
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );

    final activeCtrl = _activeFile != null ? _controllers[_activeFile] : null;
    final lineCount = activeCtrl == null ? 1 : '\n'.allMatches(activeCtrl.text).length + 1;
    final ext = _activeFile != null ? p.extension(_activeFile!).toLowerCase() : '';
    final isMarkdown = ext == '.md';
    final isJson = ext == '.json';

    final editorArea = Expanded(
      child: Column(
        children: [
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: pal.surface,
              border: Border(bottom: BorderSide(color: pal.border)),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(_showExplorer ? Icons.menu_open : Icons.folder_copy_outlined, size: 20),
                  onPressed: () => setState(() => _showExplorer = !_showExplorer),
                ),
                Expanded(
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _openFiles.length,
                    itemBuilder: (context, idx) {
                      final path = _openFiles[idx];
                      final isActive = path == _activeFile;
                      final dirty = _dirtyFiles.contains(path);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
                        child: InputChip(
                          selected: isActive,
                          selectedColor: pal.accent.withAlpha(45),
                          label: Text('${p.basename(path)}${dirty ? " *" : ""}', style: const TextStyle(fontSize: 11.5)),
                          onPressed: () => setState(() => _activeFile = path),
                          onDeleted: () {
                            setState(() {
                              _openFiles.remove(path);
                              _controllers.remove(path)?.dispose();
                              _dirtyFiles.remove(path);
                              if (_activeFile == path) {
                                _activeFile = _openFiles.isNotEmpty ? _openFiles.last : null;
                              }
                            });
                          },
                        ),
                      );
                    },
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: s.snippets,
                  icon: const Icon(Icons.playlist_add, size: 20),
                  onSelected: (val) {
                    switch (val) {
                      case 'py':
                        _createFromTemplate('main.py', 'def main():\n    print("Hello from 101 HUB IDE")\n\nif __name__ == "__main__":\n    main()\n');
                        break;
                      case 'js':
                        _createFromTemplate('index.js', 'console.log("Hello from 101 HUB IDE");\n');
                        break;
                      case 'ts':
                        _createFromTemplate('app.ts', 'const msg: string = "101 HUB IDE TypeScript";\nconsole.log(msg);\n');
                        break;
                      case 'html':
                        _createFromTemplate('index.html', '<!DOCTYPE html>\n<html>\n<head><meta charset="utf-8"><title>101 HUB</title></head>\n<body style="background:#000;color:#fff;font-family:sans-serif;text-align:center;padding:40px">\n<h1>101 HUB IDE</h1>\n<p>Live Preview Ready</p>\n</body>\n</html>\n');
                        break;
                      case 'cpp':
                        _createFromTemplate('main.cpp', '#include <iostream>\nint main() {\n    std::cout << "101 HUB IDE C++" << std::endl;\n    return 0;\n}\n');
                        break;
                      case 'rs':
                        _createFromTemplate('main.rs', 'fn main() {\n    println!("101 HUB IDE Rust");\n}\n');
                        break;
                      case 'go':
                        _createFromTemplate('main.go', 'package main\nimport "fmt"\nfunc main() {\n    fmt.Println("101 HUB IDE Go")\n}\n');
                        break;
                      case 'sh':
                        _createFromTemplate('run.sh', '#!/bin/sh\necho "101 HUB Shell"\nuname -a\n');
                        break;
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'py', child: Text('Python (main.py)')),
                    PopupMenuItem(value: 'js', child: Text('Node.js (index.js)')),
                    PopupMenuItem(value: 'ts', child: Text('TypeScript (app.ts)')),
                    PopupMenuItem(value: 'html', child: Text('HTML5 (index.html)')),
                    PopupMenuItem(value: 'cpp', child: Text('C++ (main.cpp)')),
                    PopupMenuItem(value: 'rs', child: Text('Rust (main.rs)')),
                    PopupMenuItem(value: 'go', child: Text('Go (main.go)')),
                    PopupMenuItem(value: 'sh', child: Text('Shell (run.sh)')),
                  ],
                ),
                if (_activeFile != null) ...[
                  if (isMarkdown)
                    IconButton(
                      icon: Icon(_showMdPreview ? Icons.code : Icons.visibility_outlined, size: 19),
                      onPressed: () => setState(() => _showMdPreview = !_showMdPreview),
                    ),
                  if (isJson)
                    IconButton(
                      tooltip: 'Format JSON',
                      icon: const Icon(Icons.auto_fix_high, size: 18),
                      onPressed: _formatActiveJson,
                    ),
                  IconButton(
                    icon: const Icon(Icons.find_replace, size: 19),
                    onPressed: () => setState(() => _showSearch = !_showSearch),
                  ),
                  IconButton(
                    tooltip: s.run,
                    icon: _runningCode
                        ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: pal.accent))
                        : Icon(Icons.play_arrow_rounded, color: pal.success),
                    onPressed: _runningCode ? null : _runActiveFile,
                  ),
                  IconButton(
                    tooltip: s.t('إصلاح/تطوير بالوكيل', 'AI Review & Fix'),
                    icon: Icon(Icons.auto_awesome, size: 19, color: pal.accent),
                    onPressed: () {
                      final rel = p.relative(_activeFile!, from: widget.projectDir);
                      widget.onSendToAgent(
                        s.t('راجع الملف `$rel` وأصلح أي أخطاء وقم بتطويره وتشغيله.', 'Review `$rel`, fix any bugs, improve it, and run it.'),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: s.save,
                    icon: const Icon(Icons.save_outlined, size: 19),
                    onPressed: () async {
                      await _saveActiveFile();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${s.save}: ${p.basename(_activeFile!)}')),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          if (_showSearch && _activeFile != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              color: pal.surfaceAlt,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _findCtrl,
                          decoration: InputDecoration(hintText: s.search, isDense: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _replaceCtrl,
                          decoration: InputDecoration(hintText: s.replace, isDense: true),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(onPressed: _replaceAllInActive, child: Text(s.replace)),
                      IconButton(
                        icon: const Icon(Icons.text_increase, size: 18),
                        onPressed: () => setState(() => _fontSize = (_fontSize + 1).clamp(10, 22)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.text_decrease, size: 18),
                        onPressed: () => setState(() => _fontSize = (_fontSize - 1).clamp(10, 22)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _runArgsCtrl,
                          decoration: InputDecoration(
                            hintText: s.t('وسائط التشغيل CLI Args (اختياري)', 'Optional CLI Run Arguments'),
                            isDense: true,
                          ),
                        ),
                      ),
                      Switch(
                        value: _showExtraBar,
                        onChanged: (v) => setState(() => _showExtraBar = v),
                      ),
                      Text(s.t('شريط الرموز', 'Symbols'), style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
          Expanded(
            child: _activeFile == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.code_off, size: 42, color: pal.accent.withAlpha(120)),
                        const SizedBox(height: 10),
                        Text(s.selectFileHint, textAlign: TextAlign.center),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _pickProjectFolder,
                          icon: const Icon(Icons.drive_folder_upload),
                          label: Text('${s.changeProjectFolder} (${p.basename(widget.projectDir)})'),
                        ),
                      ],
                    ),
                  )
                : _showMdPreview && isMarkdown
                    ? Markdown(data: activeCtrl!.text, selectable: true)
                    : Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              width: 42,
                              color: pal.surface,
                              padding: const EdgeInsets.only(top: 12, right: 6),
                              child: SingleChildScrollView(
                                physics: const NeverScrollableScrollPhysics(),
                                child: Text(
                                  List.generate(lineCount, (i) => '${i + 1}').join('\n'),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: _fontSize,
                                    height: 1.45,
                                    color: Colors.white38,
                                  ),
                                ),
                              ),
                            ),
                            VerticalDivider(width: 1, color: pal.border),
                            Expanded(
                              child: Container(
                                color: Colors.black,
                                child: TextField(
                                  controller: activeCtrl,
                                  maxLines: null,
                                  expands: true,
                                  keyboardType: TextInputType.multiline,
                                  style: TextStyle(fontFamily: 'monospace', fontSize: _fontSize, height: 1.45),
                                  decoration: const InputDecoration(
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding: EdgeInsets.all(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
          ),
          if (_activeFile != null && activeCtrl != null)
            Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: pal.surface,
                border: Border(top: BorderSide(color: pal.border)),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Text(
                      '${ext.isEmpty ? "TXT" : ext.substring(1).toUpperCase()}  |  UTF-8',
                      style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: Color(0xFFA1A1AA)),
                    ),
                    const Spacer(),
                    Text(
                      'Ln $lineCount  |  ${activeCtrl.text.length} chars  |  ${_dirtyFiles.contains(_activeFile) ? "MODIFIED" : "SAVED"}',
                      style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: Color(0xFFA1A1AA)),
                    ),
                  ],
                ),
              ),
            ),
          if (_showExtraBar && _activeFile != null)
            Container(
              height: 36,
              color: pal.surface,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  children: ['TAB', '{', '}', '(', ')', '[', ']', '=', ';', ':', '"', "'", '<', '>', '/', '_', r'$', '->', '=>']
                      .map((sym) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                minimumSize: const Size(34, 28),
                              ),
                              onPressed: () => _insertSymbol(sym),
                              child: Text(sym, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                            ),
                          ))
                      .toList(),
                ),
              ),
            ),
          if (_runOutput != null)
            Container(
              height: 165,
              width: double.infinity,
              decoration: BoxDecoration(
                color: pal.surface,
                border: Border(top: BorderSide(color: pal.border)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      children: [
                        StatusPill(
                          label: '${s.run} ${_runExitCode != null ? "exit:$_runExitCode" : "..."}',
                          color: _runExitCode == 0 ? pal.success : (_runExitCode == null ? pal.info : pal.danger),
                        ),
                        const Spacer(),
                        if (_runExitCode != null && _runExitCode != 0 && _activeFile != null)
                          TextButton.icon(
                            onPressed: () {
                              final rel = p.relative(_activeFile!, from: widget.projectDir);
                              widget.onSendToAgent(
                                s.t('فشل تشغيل `$rel` بالخطأ التالي، أصلحه وأعد التشغيل:\n\n$_runOutput', 'Running `$rel` failed with:\n\n$_runOutput\nPlease fix and re-run.'),
                              );
                            },
                            icon: Icon(Icons.auto_fix_high, size: 15, color: pal.accent),
                            label: Text(s.t('إصلاح بالوكيل', 'AI Fix'), style: TextStyle(fontSize: 11.5, color: pal.accent)),
                          ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(() => _runOutput = null),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Container(
                      color: Colors.black,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: SizedBox(
                            width: double.infinity,
                            child: SelectableText(
                              _runOutput!,
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    return Row(
      children: [
        if (_showExplorer) explorerWidget,
        if (_showExplorer) VerticalDivider(width: 1, color: pal.border),
        editorArea,
      ],
    );
  }
}
