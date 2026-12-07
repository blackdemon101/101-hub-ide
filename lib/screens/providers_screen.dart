import 'dart:convert';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/ai_provider.dart';
import '../models/shell_config.dart';
import '../services/ai_service.dart';
import '../theme/ide_theme.dart';

class ProvidersScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final List<AIProvider> providers;
  final String? activeProviderId;
  final ShellConfig shellConfig;
  final ValueChanged<ShellConfig> onShellConfigChanged;
  final ValueChanged<List<AIProvider>> onProvidersChanged;
  final ValueChanged<AIProvider> onSelectProvider;

  const ProvidersScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.providers,
    required this.activeProviderId,
    required this.shellConfig,
    required this.onShellConfigChanged,
    required this.onProvidersChanged,
    required this.onSelectProvider,
  });

  @override
  State<ProvidersScreen> createState() => _ProvidersScreenState();
}

class _ProvidersScreenState extends State<ProvidersScreen> {
  final Map<String, String> _testResults = {};
  final Set<String> _testingIds = {};

  Future<void> _testProvider(AIProvider p) async {
    setState(() {
      _testingIds.add(p.id);
      _testResults.remove(p.id);
    });
    try {
      final msg = await AIService.testConnection(p);
      if (mounted) setState(() => _testResults[p.id] = msg);
    } catch (e) {
      if (mounted) setState(() => _testResults[p.id] = 'Connection Fault: $e');
    } finally {
      if (mounted) setState(() => _testingIds.remove(p.id));
    }
  }

  Future<void> _editOrCreate({AIProvider? existing}) async {
    final s = widget.s;
    final pal = widget.palette;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final urlCtrl = TextEditingController(text: existing?.baseUrl ?? 'https://api.openai.com/v1');
    final keyCtrl = TextEditingController(text: existing?.apiKey ?? '');
    final modelCtrl = TextEditingController(text: existing?.model ?? 'gpt-4o');
    final headersCtrl = TextEditingController(
      text: existing != null && existing.customHeaders.isNotEmpty
          ? jsonEncode(existing.customHeaders)
          : '{}',
    );
    ApiFormat format = existing?.format ?? ApiFormat.openaiCompatible;
    double temperature = existing?.temperature ?? 0.2;
    int maxTokens = existing?.maxTokens ?? 8192;
    bool verifyBeforeAdd = true;
    bool busy = false;
    String statusMsg = '';
    List<String> fetchedModels = [];

    AIProvider buildDraft() {
      Map<String, String> parsedHeaders = {};
      try {
        final d = jsonDecode(headersCtrl.text.trim());
        if (d is Map) {
          parsedHeaders = d.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
      } catch (_) {}
      return AIProvider(
        id: existing?.id ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
        name: nameCtrl.text.trim().isEmpty ? 'Custom Provider' : nameCtrl.text.trim(),
        format: format,
        baseUrl: urlCtrl.text.trim(),
        apiKey: keyCtrl.text.trim(),
        model: modelCtrl.text.trim(),
        customHeaders: parsedHeaders,
        temperature: temperature,
        maxTokens: maxTokens,
      );
    }

    final saved = await showDialog<AIProvider>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: pal.surface,
          title: Text(existing == null ? s.addProvider : existing.name),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: InputDecoration(labelText: s.t('اسم المزود', 'Provider Name'))),
                const SizedBox(height: 8),
                DropdownButtonFormField<ApiFormat>(
                  value: format,
                  dropdownColor: pal.surfaceAlt,
                  decoration: InputDecoration(labelText: s.t('بروتوكول الاتصال', 'API Protocol')),
                  items: const [
                    DropdownMenuItem(value: ApiFormat.openaiCompatible, child: Text('OpenAI-Compatible (Universal)')),
                    DropdownMenuItem(value: ApiFormat.gemini, child: Text('Google Gemini API')),
                    DropdownMenuItem(value: ApiFormat.anthropic, child: Text('Anthropic Claude API')),
                  ],
                  onChanged: (v) => setDlg(() => format = v ?? ApiFormat.openaiCompatible),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(labelText: 'Endpoint Base URL'),
                  onChanged: (v) {
                    setDlg(() => format = AIProvider.detectFormatFromUrl(v));
                  },
                ),
                const SizedBox(height: 8),
                TextField(controller: keyCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'API Key')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: 'Model Identifier')),
                    ),
                    IconButton(
                      tooltip: s.t('استعلام النماذج المتاحة', 'Query Available Models'),
                      icon: const Icon(Icons.cloud_download_outlined),
                      onPressed: busy
                          ? null
                          : () async {
                              setDlg(() {
                                busy = true;
                                statusMsg = 'Querying endpoint...';
                              });
                              try {
                                final models = await AIService.fetchAvailableModels(buildDraft());
                                setDlg(() {
                                  fetchedModels = models;
                                  if (models.isNotEmpty && modelCtrl.text.trim().isEmpty) {
                                    modelCtrl.text = models.first;
                                  }
                                  statusMsg = '${models.length} models retrieved.';
                                });
                              } catch (e) {
                                setDlg(() => statusMsg = 'Error: $e');
                              } finally {
                                setDlg(() => busy = false);
                              }
                            },
                    ),
                  ],
                ),
                if (fetchedModels.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      dropdownColor: pal.surfaceAlt,
                      decoration: InputDecoration(labelText: s.t('قائمة النماذج', 'Available Models'), isDense: true),
                      items: fetchedModels.take(80).map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                      onChanged: (v) {
                        if (v != null) setDlg(() => modelCtrl.text = v);
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: headersCtrl,
                  decoration: InputDecoration(labelText: s.t('ترويسات HTTP إضافية (JSON)', 'Custom HTTP Headers (JSON)')),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('Temperature: ${temperature.toStringAsFixed(1)}', style: const TextStyle(fontSize: 12)),
                    Expanded(
                      child: Slider(
                        value: temperature,
                        min: 0,
                        max: 1.5,
                        divisions: 15,
                        onChanged: (v) => setDlg(() => temperature = v),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('التحقق من الاتصال قبل الحفظ', 'Verify Endpoint Connectivity Before Saving'), style: const TextStyle(fontSize: 12.5)),
                  value: verifyBeforeAdd,
                  onChanged: (v) => setDlg(() => verifyBeforeAdd = v),
                ),
                if (statusMsg.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(statusMsg, style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final item = buildDraft();
                      if (verifyBeforeAdd) {
                        setDlg(() {
                          busy = true;
                          statusMsg = s.t('جارٍ التحقق من الاتصال...', 'Verifying connectivity...');
                        });
                        try {
                          await AIService.testConnection(item);
                          if (ctx.mounted) Navigator.pop(ctx, item);
                        } catch (e) {
                          setDlg(() {
                            busy = false;
                            statusMsg = 'Verification Failed: $e';
                          });
                        }
                      } else {
                        Navigator.pop(ctx, item);
                      }
                    },
              child: busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(verifyBeforeAdd ? s.t('تحقق وحفظ', 'Verify & Save') : s.save),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    final list = List<AIProvider>.from(widget.providers);
    final idx = list.indexWhere((e) => e.id == saved.id);
    if (idx >= 0) {
      list[idx] = saved;
    } else {
      list.add(saved);
    }
    widget.onProvidersChanged(list);
    widget.onSelectProvider(saved);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editOrCreate(),
        backgroundColor: pal.accent,
        foregroundColor: pal.onAccent,
        icon: const Icon(Icons.add),
        label: Text(s.addProvider),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
        children: [
          HubCard(
            palette: pal,
            margin: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.t('حوكمة صلاحيات الوكيل وبيئة التنفيذ', 'Autonomous Agent Execution Governance'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('تفويض البيئة الكاملة للوكيل (تثبيت الحزم، إدارة الحاويات، أوامر النظام و Root)', 'Unrestricted Autonomous Environment Control (Provisioning, Containers, Root/Shell)'), style: const TextStyle(fontSize: 12)),
                  value: widget.shellConfig.unrestrictedAgent,
                  onChanged: (v) => widget.onShellConfigChanged(widget.shellConfig.copyWith(unrestrictedAgent: v)),
                ),
                Row(
                  children: [
                    Text('${s.t("الحد الأقصى للخطوات المتسلسلة", "Max Autonomous Steps")}: ${widget.shellConfig.maxAgentSteps}', style: const TextStyle(fontSize: 12)),
                    Expanded(
                      child: Slider(
                        value: widget.shellConfig.maxAgentSteps.toDouble(),
                        min: 5,
                        max: 25,
                        divisions: 20,
                        onChanged: (v) => widget.onShellConfigChanged(widget.shellConfig.copyWith(maxAgentSteps: v.round())),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ...List.generate(widget.providers.length, (i) {
            final p = widget.providers[i];
            final isActive = p.id == widget.activeProviderId;
            final isTesting = _testingIds.contains(p.id);
            final testRes = _testResults[p.id];

            return HubCard(
              palette: pal,
              margin: const EdgeInsets.only(bottom: 10),
              borderColor: isActive ? pal.accent : pal.border,
              onTap: () => widget.onSelectProvider(p),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isActive ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: isActive ? pal.accent : const Color(0xFF71717A),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                            Text(
                              '${p.model}  |  ${p.format.name}',
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFFA1A1AA)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        onPressed: () => _editOrCreate(existing: p),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 19),
                        onPressed: widget.providers.length <= 1
                            ? null
                            : () {
                                final updated = List<AIProvider>.from(widget.providers)..removeAt(i);
                                widget.onProvidersChanged(updated);
                                if (isActive) widget.onSelectProvider(updated.first);
                              },
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 30, top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.apiKey.isEmpty ? s.t('[تنبيه] مفتاح API غير مُعدّ', '[UNCONFIGURED] API Key Required') : p.baseUrl,
                          style: TextStyle(fontSize: 11.5, color: p.apiKey.isEmpty ? pal.warning : const Color(0xFFD4D4D8)),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: isTesting ? null : () => _testProvider(p),
                          icon: isTesting
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.bolt, size: 15),
                          label: Text(s.testConnection),
                        ),
                        if (testRes != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(testRes, style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace')),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
