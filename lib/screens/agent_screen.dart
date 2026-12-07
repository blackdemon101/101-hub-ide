import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/app_strings.dart';
import '../models/ai_provider.dart';
import '../models/shell_config.dart';
import '../services/agent_tools.dart';
import '../services/ai_service.dart';
import '../theme/ide_theme.dart';

class AgentScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final List<AIProvider> providers;
  final AIProvider? activeProvider;
  final ValueChanged<AIProvider> onSelectProvider;
  final String projectDir;
  final ShellConfig shellConfig;
  final ValueChanged<ShellConfig> onShellConfigChanged;
  final VoidCallback onFilesChanged;
  final String? pendingPrompt;
  final VoidCallback onClearPendingPrompt;

  const AgentScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.providers,
    required this.activeProvider,
    required this.onSelectProvider,
    required this.projectDir,
    required this.shellConfig,
    required this.onShellConfigChanged,
    required this.onFilesChanged,
    this.pendingPrompt,
    required this.onClearPendingPrompt,
  });

  @override
  State<AgentScreen> createState() => _AgentScreenState();
}

class _AgentScreenState extends State<AgentScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<AgentMessage> _messages = [];
  final List<ToolExecutionResult> _liveTools = [];
  bool _isRunning = false;
  AgentCancellationToken? _cancelToken;
  String _persona = 'autonomous';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('agent_chat_history');
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        if (mounted) {
          setState(() {
            _messages.clear();
            _messages.addAll(
              decoded.map((e) => AgentMessage.fromJson(e as Map<String, dynamic>)),
            );
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final tail = _messages.length > 40 ? _messages.sublist(_messages.length - 40) : _messages;
    await prefs.setString('agent_chat_history', jsonEncode(tail.map((e) => e.toJson()).toList()));
  }

  @override
  void didUpdateWidget(covariant AgentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingPrompt != null &&
        widget.pendingPrompt!.isNotEmpty &&
        widget.pendingPrompt != oldWidget.pendingPrompt) {
      _inputCtrl.text = widget.pendingPrompt!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onClearPendingPrompt();
      });
    }
  }

  String _personaPrefix(S s) {
    switch (_persona) {
      case 'cyber':
        return s.isAr ? '[وضع الخبير السيبراني] ' : '[Cybersecurity Mode] ';
      case 'android':
        return s.isAr ? '[وضع مهندس نظام أندرويد و Root] ' : '[Android Root/System Mode] ';
      case 'coder':
        return s.isAr ? '[وضع مهندس البرمجيات الشامل] ' : '[Full-Stack Architect Mode] ';
      default:
        return '';
    }
  }

  Future<void> _send([String? quickPrompt]) async {
    final raw = (quickPrompt ?? _inputCtrl.text).trim();
    if (raw.isEmpty || _isRunning) return;
    final provider = widget.activeProvider;
    if (provider == null ||
        (provider.apiKey.isEmpty &&
            !provider.baseUrl.contains('127.0.0.1') &&
            !provider.baseUrl.contains('localhost'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.s.needApiKey)),
      );
      return;
    }

    final text = '${_personaPrefix(widget.s)}$raw';
    final token = AgentCancellationToken();

    setState(() {
      _messages.add(AgentMessage(role: 'user', content: text));
      if (quickPrompt == null) _inputCtrl.clear();
      _isRunning = true;
      _cancelToken = token;
      _liveTools.clear();
    });
    _saveHistory();
    _scrollToBottom();

    try {
      final reply = await AIService.runAgentTurn(
        provider: provider,
        history: _messages,
        projectDir: widget.projectDir,
        shellConfig: widget.shellConfig,
        lang: widget.s.lang,
        cancelToken: token,
        onToolExecuted: (res) {
          if (!mounted) return;
          setState(() => _liveTools.add(res));
          _scrollToBottom();
        },
        onFilesChanged: widget.onFilesChanged,
        onShellConfigUpdated: widget.onShellConfigChanged,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(reply);
        _liveTools.clear();
      });
      _saveHistory();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(AgentMessage(role: 'assistant', content: 'Error:\n`$e`'));
      });
    } finally {
      if (mounted) {
        setState(() {
          _isRunning = false;
          _cancelToken = null;
        });
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showToolOutputDialog(ToolExecutionResult t) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: widget.palette.surface,
        title: Row(
          children: [
            Icon(
              t.success ? Icons.check_circle_outline : Icons.error_outline,
              color: t.success ? widget.palette.success : widget.palette.danger,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(t.toolName, style: const TextStyle(fontSize: 15, fontFamily: 'monospace'))),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                t.output,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: t.output));
              Navigator.pop(ctx);
            },
            child: Text(widget.s.t('نسخ', 'Copy')),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.s.close)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;
    final starters = s.isAr
        ? [
            'افحص بيئة جهازي الكاملة والأدوات المثبتة وصلاحيات Root',
            'ثبّت بيئة Linux PRoot (Alpine) مع Python و Git و Nmap تلقائيًا',
            'أنشئ تطبيق ويب متكامل في مجلد المشروع واختبره',
            'نفّذ فحص الشبكة المحلية LAN والمنافذ المفتوحة',
            'افحص تطبيقات أندرويد المثبتة وقدم تقريرًا أمنيًا',
          ]
        : [
            'Inspect full device environment, Root status & installed tools',
            'Auto-bootstrap Alpine Linux PRoot with Python, Git & Nmap',
            'Build and test a complete web project in workspace',
            'Run LAN discovery & open port security scan',
            'Inspect installed Android apps and summarize risks',
          ];

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: pal.surface,
            border: Border(bottom: BorderSide(color: pal.border)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, size: 18, color: pal.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isDense: true,
                        isExpanded: true,
                        dropdownColor: pal.surfaceAlt,
                        value: widget.activeProvider?.id,
                        hint: Text(s.chooseProvider),
                        items: widget.providers
                            .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text('${p.name} • ${p.model}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                                ))
                            .toList(),
                        onChanged: (id) {
                          if (id == null) return;
                          final found = widget.providers.firstWhere((p) => p.id == id);
                          widget.onSelectProvider(found);
                        },
                      ),
                    ),
                  ),
                  StatusPill(
                    label: widget.shellConfig.modeDisplayName,
                    color: widget.shellConfig.isRootMode ? pal.danger : pal.info,
                    icon: widget.shellConfig.isRootMode ? Icons.admin_panel_settings : Icons.terminal,
                  ),
                  IconButton(
                    tooltip: s.clearChat,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                    onPressed: _isRunning
                        ? null
                        : () {
                            setState(() {
                              _messages.clear();
                              _liveTools.clear();
                            });
                            _saveHistory();
                          },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 30,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _personaChip('autonomous', s.t('تحكم مستقل شامل', 'Full Autonomous'), Icons.bolt, pal),
                    const SizedBox(width: 6),
                    _personaChip('coder', s.t('مهندس برمجيات', 'Software Architect'), Icons.code, pal),
                    const SizedBox(width: 6),
                    _personaChip('cyber', s.t('أمن سيبراني', 'Cyber Ops'), Icons.security, pal),
                    const SizedBox(width: 6),
                    _personaChip('android', s.t('أندرويد و Root', 'Android & Root'), Icons.android, pal),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset('assets/logo_101.jpg', width: 96, height: 76, fit: BoxFit.cover),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '101 HUB AUTONOMOUS AGENT',
                          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, letterSpacing: 1.2, color: pal.accent),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${s.agentSubtitle}\n\nWorkspace: ${widget.projectDir}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: starters
                              .map((q) => ActionChip(
                                    backgroundColor: pal.surfaceAlt,
                                    side: BorderSide(color: pal.border),
                                    label: Text(q, style: const TextStyle(fontSize: 11.5)),
                                    onPressed: () => _send(q),
                                  ))
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(12),
                  itemCount: _messages.length + (_isRunning ? 1 : 0),
                  itemBuilder: (context, idx) {
                    if (idx == _messages.length) {
                      return Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: pal.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: pal.accent.withAlpha(110)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: pal.accent),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(s.agentWorking, style: const TextStyle(fontWeight: FontWeight.bold))),
                                TextButton.icon(
                                  onPressed: () => _cancelToken?.cancel(),
                                  icon: Icon(Icons.stop_circle_outlined, size: 17, color: pal.danger),
                                  label: Text(s.t('إيقاف', 'Stop'), style: TextStyle(color: pal.danger, fontSize: 12)),
                                ),
                              ],
                            ),
                            if (_liveTools.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              ..._liveTools.map((t) => _ToolChip(
                                    result: t,
                                    palette: pal,
                                    onTap: () => _showToolOutputDialog(t),
                                  )),
                            ],
                          ],
                        ),
                      );
                    }
                    final msg = _messages[idx];
                    final isUser = msg.role == 'user';
                    return Align(
                      alignment: isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                      child: Container(
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.92),
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isUser ? pal.accent : pal.card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: isUser ? pal.accent : pal.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (msg.toolResults.isNotEmpty) ...[
                              ...msg.toolResults.map((t) => _ToolChip(
                                    result: t,
                                    palette: pal,
                                    onTap: () => _showToolOutputDialog(t),
                                  )),
                              const SizedBox(height: 6),
                            ],
                            isUser
                                ? SelectableText(
                                    msg.content,
                                    style: TextStyle(color: pal.onAccent, fontWeight: FontWeight.w600),
                                  )
                                : MarkdownBody(
                                    data: msg.content,
                                    selectable: true,
                                    styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
                                      p: const TextStyle(color: Colors.white, height: 1.45),
                                      code: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        backgroundColor: pal.surfaceAlt,
                                        color: pal.accent,
                                      ),
                                      codeblockDecoration: BoxDecoration(
                                        color: Colors.black,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: pal.border),
                                      ),
                                    ),
                                  ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: BoxDecoration(
              color: pal.surface,
              border: Border(top: BorderSide(color: pal.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    minLines: 1,
                    maxLines: 5,
                    decoration: InputDecoration(
                      hintText: s.agentHint,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _isRunning ? null : () => _send(),
                  style: FilledButton.styleFrom(
                    backgroundColor: pal.accent,
                    foregroundColor: pal.onAccent,
                    padding: const EdgeInsets.all(14),
                    shape: const CircleBorder(),
                  ),
                  child: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _personaChip(String id, String label, IconData icon, IdePalette pal) {
    final selected = _persona == id;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      avatar: Icon(icon, size: 14, color: selected ? pal.onAccent : Colors.white70),
      label: Text(label, style: TextStyle(fontSize: 11, color: selected ? pal.onAccent : Colors.white)),
      selectedColor: pal.accent,
      backgroundColor: pal.surfaceAlt,
      side: BorderSide(color: selected ? pal.accent : pal.border),
      onSelected: (_) => setState(() => _persona = id),
    );
  }
}

class _ToolChip extends StatelessWidget {
  final ToolExecutionResult result;
  final IdePalette palette;
  final VoidCallback onTap;

  const _ToolChip({
    required this.result,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = result.success ? palette.success : palette.danger;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: palette.surfaceAlt,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.withAlpha(130)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              result.success ? Icons.check_circle_outline : Icons.error_outline,
              size: 14,
              color: c,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                result.summary,
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.white),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.open_in_new, size: 12, color: Colors.white54),
          ],
        ),
      ),
    );
  }
}
