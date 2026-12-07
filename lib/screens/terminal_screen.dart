import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';

class _TerminalTabSession {
  final String id;
  final String title;
  final List<String> logs = [];
  final List<String> history = [];
  int histIdx = -1;
  bool running = false;
  String? activeTaskId;

  _TerminalTabSession({required this.id, required this.title});
}

class TerminalScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final ValueChanged<ShellConfig> onShellConfigChanged;
  final VoidCallback onFilesChanged;
  final void Function(String prompt) onSendToAgent;
  final String? pendingCommand;
  final VoidCallback onClearPendingCommand;

  const TerminalScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onShellConfigChanged,
    required this.onFilesChanged,
    required this.onSendToAgent,
    this.pendingCommand,
    required this.onClearPendingCommand,
  });

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final TextEditingController _cmdCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<_TerminalTabSession> _sessions = [];
  int _activeSessionIdx = 0;
  Map<String, dynamic> _deviceInfo = {};
  Timer? _pollTimer;

  _TerminalTabSession get _activeSession => _sessions[_activeSessionIdx];

  @override
  void initState() {
    super.initState();
    _sessions.add(_TerminalTabSession(id: '1', title: 'TTY #1'));
    _loadInfo();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TerminalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingCommand != null &&
        widget.pendingCommand!.isNotEmpty &&
        widget.pendingCommand != oldWidget.pendingCommand) {
      final cmd = widget.pendingCommand!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onClearPendingCommand();
        _runCommand(cmd);
      });
    }
  }

  Future<void> _loadInfo() async {
    final info = await ShellService.getDeviceInfo();
    if (!mounted) return;
    setState(() {
      _deviceInfo = info;
      final sess = _activeSession;
      if (sess.logs.isEmpty) {
        sess.logs.add('101 HUB Universal Terminal | Mode: ${widget.shellConfig.modeDisplayName}');
        sess.logs.add('ABI: ${info['abi']} | Root(su): ${info['hasSu']} (${info['rootManager']}) | Termux: ${info['hasTermuxBin']} | Shizuku: ${info['shizukuInstalled']}');
        sess.logs.add('Working Dir: ${widget.projectDir}');
      }
    });
  }

  void _addSession() {
    final nextNum = _sessions.length + 1;
    setState(() {
      _sessions.add(_TerminalTabSession(id: '$nextNum', title: 'TTY #$nextNum'));
      _activeSessionIdx = _sessions.length - 1;
    });
  }

  Future<void> _runCommand([String? overrideCmd, bool asBackground = false]) async {
    final sess = _activeSession;
    final cmd = (overrideCmd ?? _cmdCtrl.text).trim();
    if (cmd.isEmpty || sess.running) return;
    if (overrideCmd == null) _cmdCtrl.clear();

    sess.history.add(cmd);
    sess.histIdx = sess.history.length;

    setState(() {
      sess.running = true;
      sess.logs.add('\$ $cmd');
    });
    _scrollToBottom();

    if (asBackground) {
      final startRes = await ShellService.startTask(
        command: cmd,
        workingDir: widget.projectDir,
        config: widget.shellConfig,
      );
      if (!mounted) return;
      if (startRes['started'] == true) {
        final taskId = startRes['taskId'] as String;
        setState(() {
          sess.activeTaskId = taskId;
          sess.logs.add('[Started streaming task #$taskId]');
        });
        _pollTimer?.cancel();
        String lastLog = '';
        _pollTimer = Timer.periodic(const Duration(milliseconds: 600), (t) async {
          if (!mounted) {
            t.cancel();
            return;
          }
          final st = await ShellService.getTaskStatus(taskId);
          if (!st.found) {
            t.cancel();
            setState(() {
              sess.running = false;
              sess.activeTaskId = null;
            });
            return;
          }
          if (st.log.length > lastLog.length) {
            final delta = st.log.substring(lastLog.length);
            lastLog = st.log;
            setState(() => sess.logs.add(delta.trimRight()));
            _scrollToBottom();
          }
          if (st.finished) {
            t.cancel();
            setState(() {
              sess.logs.add('[exit: ${st.exitCode}]');
              sess.running = false;
              sess.activeTaskId = null;
            });
            widget.onFilesChanged();
            _scrollToBottom();
          }
        });
      } else {
        setState(() {
          sess.logs.add('Error starting task: ${startRes['error']}');
          sess.running = false;
        });
      }
      return;
    }

    final res = await ShellService.exec(
      command: cmd,
      workingDir: widget.projectDir,
      config: widget.shellConfig,
      timeoutSec: 180,
    );

    if (!mounted) return;
    setState(() {
      if (res.combinedOutput.isNotEmpty) {
        sess.logs.add(res.combinedOutput);
      }
      sess.logs.add('[exit: ${res.exitCode}]');
      sess.running = false;
    });
    widget.onFilesChanged();
    _scrollToBottom();
  }

  Future<void> _killActiveTask() async {
    final id = _activeSession.activeTaskId;
    if (id != null) {
      await ShellService.killTask(id);
      setState(() {
        _activeSession.logs.add('^C [Killed task #$id]');
        _activeSession.running = false;
        _activeSession.activeTaskId = null;
      });
    }
  }

  void _historyStep(int delta) {
    final sess = _activeSession;
    if (sess.history.isEmpty) return;
    sess.histIdx = (sess.histIdx + delta).clamp(0, sess.history.length - 1);
    _cmdCtrl.text = sess.history[sess.histIdx];
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  void _openEnvSettings() {
    final s = widget.s;
    final pal = widget.palette;
    final rootfsCtrl = TextEditingController(text: widget.shellConfig.rootfsPath);
    final prootCtrl = TextEditingController(text: widget.shellConfig.prootPath);
    final rishCtrl = TextEditingController(text: widget.shellConfig.rishPath);
    ShellMode selectedMode = widget.shellConfig.mode;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: pal.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.terminalSetup, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                DropdownButtonFormField<ShellMode>(
                  value: selectedMode,
                  dropdownColor: pal.surfaceAlt,
                  decoration: InputDecoration(labelText: s.modeLabel),
                  items: const [
                    DropdownMenuItem(value: ShellMode.sandbox, child: Text('Sandbox Shell (/system/bin/sh - Non-Root)')),
                    DropdownMenuItem(value: ShellMode.proot, child: Text('PRoot Linux Container (Non-Root)')),
                    DropdownMenuItem(value: ShellMode.termux, child: Text('Termux Prefix Shell')),
                    DropdownMenuItem(value: ShellMode.shizuku, child: Text('Shizuku Privileged Shell (rish)')),
                    DropdownMenuItem(value: ShellMode.rootShell, child: Text('Root Shell (su)')),
                    DropdownMenuItem(value: ShellMode.rootChroot, child: Text('Root Chroot (su + Linux RootFS)')),
                  ],
                  onChanged: (v) => setModalState(() => selectedMode = v ?? ShellMode.sandbox),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rootfsCtrl,
                  decoration: InputDecoration(labelText: 'RootFS Path (${_deviceInfo['filesDir'] ?? ''}/rootfs_alpine_aarch64)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: prootCtrl,
                  decoration: const InputDecoration(labelText: 'PRoot Binary Path'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rishCtrl,
                  decoration: const InputDecoration(labelText: 'Shizuku rish Script Path (optional)'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Spacer(),
                    FilledButton(
                      onPressed: () {
                        widget.onShellConfigChanged(
                          widget.shellConfig.copyWith(
                            mode: selectedMode,
                            rootfsPath: rootfsCtrl.text.trim(),
                            prootPath: prootCtrl.text.trim(),
                            rishPath: rishCtrl.text.trim(),
                          ),
                        );
                        Navigator.pop(ctx);
                      },
                      child: Text(s.save),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;
    final sess = _activeSession;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: pal.surface,
            border: Border(bottom: BorderSide(color: pal.border)),
          ),
          child: Row(
            children: [
              StatusPill(
                label: widget.shellConfig.modeDisplayName,
                color: widget.shellConfig.isRootMode ? pal.danger : pal.accent,
                icon: Icons.memory,
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: _openEnvSettings,
                icon: const Icon(Icons.tune, size: 15),
                label: Text(s.modeLabel, style: const TextStyle(fontSize: 12)),
              ),
              const Spacer(),
              IconButton(
                tooltip: s.t('اسأل الوكيل', 'Ask AI'),
                icon: Icon(Icons.auto_awesome, size: 18, color: pal.accent),
                onPressed: () => widget.onSendToAgent(
                  s.t('ساعدني في تحليل مخرجات الطرفية التالية:\n\n${sess.logs.take(40).join('\n')}', 'Help analyze this terminal output:\n\n${sess.logs.take(40).join('\n')}'),
                ),
              ),
              IconButton(
                tooltip: s.copyOutput,
                icon: const Icon(Icons.copy_all, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: sess.logs.join('\n')));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.copyOutput)));
                },
              ),
              IconButton(
                tooltip: s.clearScreen,
                icon: const Icon(Icons.clear_all, size: 18),
                onPressed: () => setState(() => sess.logs.clear()),
              ),
            ],
          ),
        ),
        // Multi-session tab bar
        Container(
          height: 36,
          color: pal.surfaceAlt,
          child: Row(
            children: [
              Expanded(
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _sessions.length,
                  itemBuilder: (_, idx) {
                    final active = idx == _activeSessionIdx;
                    final tab = _sessions[idx];
                    return InkWell(
                      onTap: () => setState(() => _activeSessionIdx = idx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: active ? Colors.black : Colors.transparent,
                          border: Border(
                            bottom: BorderSide(
                              color: active ? pal.accent : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              tab.title,
                              style: TextStyle(fontSize: 12, fontWeight: active ? FontWeight.bold : FontWeight.normal),
                            ),
                            if (_sessions.length > 1) ...[
                              const SizedBox(width: 6),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _sessions.removeAt(idx);
                                    if (_activeSessionIdx >= _sessions.length) {
                                      _activeSessionIdx = _sessions.length - 1;
                                    }
                                  });
                                },
                                child: const Icon(Icons.close, size: 13),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, size: 18),
                onPressed: _addSession,
              ),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            children: [
              'id && uname -a',
              'ls -la',
              'ip addr',
              'cat /proc/net/arp',
              'ps -A | head -n 30',
              'df -h',
              'python3 --version',
            ]
                .map((cmd) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        label: Text(cmd, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                        onPressed: () => _runCommand(cmd),
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            color: Colors.black,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(12),
                itemCount: sess.logs.length,
                itemBuilder: (_, i) => SelectableText(
                  sess.logs[i],
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.2,
                    height: 1.38,
                    color: sess.logs[i].startsWith('\$') ? pal.accent : Colors.white70,
                    fontWeight: sess.logs[i].startsWith('\$') ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: pal.surface,
              border: Border(top: BorderSide(color: pal.border)),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up, size: 20),
                    onPressed: () => _historyStep(-1),
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                    onPressed: () => _historyStep(1),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _cmdCtrl,
                      onSubmitted: (_) {
                        if (sess.activeTaskId != null) {
                          final txt = _cmdCtrl.text;
                          _cmdCtrl.clear();
                          ShellService.sendTaskInput(sess.activeTaskId!, txt);
                          setState(() => sess.logs.add('> $txt'));
                        } else {
                          _runCommand();
                        }
                      },
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                      decoration: InputDecoration(
                        prefixText: sess.activeTaskId != null ? 'stdin> ' : '\$ ',
                        hintText: sess.activeTaskId != null
                            ? 'Send stdin to running process...'
                            : 'Enter shell command...',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (sess.activeTaskId != null)
                    IconButton(
                      tooltip: 'Terminate Task (SIGINT)',
                      icon: Icon(Icons.stop_circle, color: pal.danger),
                      onPressed: _killActiveTask,
                    )
                  else ...[
                    IconButton(
                      tooltip: s.t('تشغيل كعملية متدفقة مستمرة', 'Execute Streaming Process'),
                      icon: Icon(Icons.stream, color: pal.accent),
                      onPressed: sess.running ? null : () => _runCommand(null, true),
                    ),
                    FilledButton(
                      onPressed: sess.running ? null : () => _runCommand(),
                      child: sess.running
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.play_arrow),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
