import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';

class GitScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final VoidCallback onFilesChanged;
  final void Function(String prompt) onSendToAgent;

  const GitScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onFilesChanged,
    required this.onSendToAgent,
  });

  @override
  State<GitScreen> createState() => _GitScreenState();
}

class _GitScreenState extends State<GitScreen> {
  final TextEditingController _cloneUrlCtrl = TextEditingController();
  final TextEditingController _commitMsgCtrl = TextEditingController(text: 'Update via 101 HUB IDE');
  final TextEditingController _branchCtrl = TextEditingController();
  String _output = '';
  bool _busy = false;

  Future<void> _runGit(String cmd) async {
    setState(() => _busy = true);
    final res = await ShellService.exec(
      command: cmd,
      workingDir: widget.projectDir,
      config: widget.shellConfig,
    );
    if (!mounted) return;
    setState(() {
      _output = res.combinedOutput.isEmpty ? '(Command completed with exit ${res.exitCode})' : res.combinedOutput;
      _busy = false;
    });
    widget.onFilesChanged();
  }

  Future<void> _createGitignore() async {
    const content = '''
.DS_Store
__pycache__/
*.pyc
node_modules/
.env
build/
.dart_tool/
*.apk
*.log
''';
    await File(p.join(widget.projectDir, '.gitignore')).writeAsString(content);
    widget.onFilesChanged();
    if (!mounted) return;
    setState(() => _output = 'Created standard .gitignore in ${widget.projectDir}');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SectionBanner(
          title: s.tabGit,
          subtitle: s.t('إدارة Git الكاملة: Clone, Status, Diff, Commit, Branch, Log، مع كاتب رسائل الـ Commit بالذكاء الاصطناعي', 'Full Git Studio: Clone, Status, Diff, Commit, Branch, Log & AI Commit Generator'),
          icon: Icons.merge_type,
          palette: pal,
        ),
        const SizedBox(height: 10),
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _runGit('git status'),
                    icon: const Icon(Icons.info_outline, size: 17),
                    label: const Text('Status'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _runGit('git diff'),
                    icon: const Icon(Icons.difference, size: 17),
                    label: const Text('Diff'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _runGit('git log --oneline -n 20'),
                    icon: const Icon(Icons.history, size: 17),
                    label: const Text('Log'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _runGit('git init'),
                    icon: const Icon(Icons.add_box_outlined, size: 17),
                    label: const Text('git init'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _createGitignore,
                    icon: const Icon(Icons.rule, size: 17),
                    label: const Text('.gitignore'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _cloneUrlCtrl,
                        decoration: const InputDecoration(hintText: 'https://github.com/user/repo.git', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _busy || _cloneUrlCtrl.text.trim().isEmpty
                          ? null
                          : () => _runGit('git clone "${_cloneUrlCtrl.text.trim()}"'),
                      child: const Text('Clone'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commitMsgCtrl,
                        decoration: const InputDecoration(labelText: 'Commit Message', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _runGit('git add -A && git commit -m "${_commitMsgCtrl.text.trim()}"'),
                      child: const Text('Add & Commit'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _branchCtrl,
                        decoration: const InputDecoration(hintText: 'Branch name...', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: _busy || _branchCtrl.text.trim().isEmpty
                          ? null
                          : () => _runGit('git checkout -b "${_branchCtrl.text.trim()}"'),
                      child: const Text('New Branch'),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _runGit('git branch -a'),
                      child: const Text('Branches'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _runGit('git pull'),
                    icon: const Icon(Icons.cloud_download_outlined, size: 16),
                    label: const Text('Pull'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _runGit('git push'),
                    icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                    label: const Text('Push'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => widget.onSendToAgent(
                      s.t('حلل تغييرات Git التالية واكتب رسالة Commit احترافية:\n\n$_output', 'Analyze these Git changes and write a clean commit summary:\n\n$_output'),
                    ),
                    icon: Icon(Icons.auto_awesome, size: 16, color: pal.accent),
                    label: Text(s.t('ملخص بالوكيل', 'AI Commit/Review')),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_busy) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(color: pal.accent),
        ],
        if (_output.isNotEmpty) ...[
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
              child: SelectableText(_output, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ],
      ],
    );
  }
}
