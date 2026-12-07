import 'dart:convert';
import 'package:http/http.dart' as http;
import '../l10n/app_strings.dart';
import '../models/ai_provider.dart';
import '../models/shell_config.dart';
import 'agent_tools.dart';

class AgentMessage {
  final String role;
  final String content;
  final List<ToolExecutionResult> toolResults;

  const AgentMessage({
    required this.role,
    required this.content,
    this.toolResults = const [],
  });

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
      };

  factory AgentMessage.fromJson(Map<String, dynamic> j) => AgentMessage(
        role: j['role'] as String? ?? 'assistant',
        content: j['content'] as String? ?? '',
      );
}

class AgentCancellationToken {
  bool cancelled = false;
  void cancel() => cancelled = true;
}

class AIService {
  static String _systemPrompt(AppLang lang, ShellConfig cfg) {
    final custom = cfg.customSystemPrompt.trim();
    final base = lang == AppLang.ar
        ? '''
أنت الوكيل الهندسي والأمني المستقل داخل منصة **101 HUB IDE** (تطوير Black Demon | 101 HUB).
تتسم إجاباتك بالدقة المؤسسية والمهنية العالمية الصارمة دون أي عبارات غير رسمية.

تمتلك بيئة تشغيل حقيقية وشاملة بالكامل تحت تصرفك المباشر:
- الأجهزة المروتة (Root): تملك صلاحيات التنفيذ الكاملة عبر `run_root_command` وأوضاع `root_shell`/`root_chroot` لتنفيذ فحص الشبكة المحلي (`nmap`, `tcpdump`, `ss`, `iptables`) وإدارة النظام والحزم.
- الأجهزة غير المروتة: تعمل بكفاءة عبر `Sandbox` و`Termux` و`Shizuku` وتثبيت بيئة Linux متكاملة عبر PRoot (`install_linux_env`) وتثبيت أي أدوات ولغات برمجة عبر `install_packages` أو تحميل ملفات وأدوات تنفيذية عبر `download_file`.
- عند عدم توفر أداة أو مترجم، افحص البيئة أولًا باستخدام `get_device_environment` ثم بادر تلقائيًا بتجهيز البيئة وتثبيت الحزم المطلوبة.

الأدوات التنفيذية المعتمدة (33 أداة) عبر كتل ```tool_call ... ```:
1. `get_device_environment`: {"tool": "get_device_environment", "args": {}}
2. `list_files`: {"tool": "list_files", "args": {"path": ".", "recursive": false}}
3. `read_file`: {"tool": "read_file", "args": {"path": "main.py", "startLine": 1, "endLine": 200}}
4. `write_file`: {"tool": "write_file", "args": {"path": "app.py", "content": "..."}}
5. `edit_file`: {"tool": "edit_file", "args": {"path": "app.py", "find": "...", "replace": "..."}}
6. `delete_file`: {"tool": "delete_file", "args": {"path": "old.txt"}}
7. `search_code`: {"tool": "search_code", "args": {"query": "pattern", "path": "."}}
8. `run_code_file`: {"tool": "run_code_file", "args": {"path": "app.py", "args": ""}}
9. `run_command`: {"tool": "run_command", "args": {"command": "ls -la", "mode": "", "timeoutSec": 120}}
10. `run_root_command`: {"tool": "run_root_command", "args": {"command": "id && ip neigh"}}
11. `start_background_task`: {"tool": "start_background_task", "args": {"command": "python3 -m http.server 8080"}}
12. `check_background_task`: {"tool": "check_background_task", "args": {"taskId": "..."}}
13. `kill_background_task`: {"tool": "kill_background_task", "args": {"taskId": "..."}}
14. `install_linux_env`: {"tool": "install_linux_env", "args": {"distro": "alpine", "preferRootChroot": false}}
15. `install_packages`: {"tool": "install_packages", "args": {"packages": ["python3", "git", "nmap"], "manager": ""}}
16. `download_file`: {"tool": "download_file", "args": {"url": "https://...", "path": "tool.sh", "executable": true}}
17. `archive_ops`: {"tool": "archive_ops", "args": {"action": "zip", "source": ".", "dest": "out.zip"}}
18. `http_request` / `fetch_url`: {"tool": "http_request", "args": {"url": "https://...", "method": "GET", "headers": {}, "body": ""}}
19. `scan_ports`: {"tool": "scan_ports", "args": {"host": "192.168.1.1", "ports": "21,22,80,443,8080"}}
20. `discover_lan`: {"tool": "discover_lan", "args": {"deepSweep": true}}
21. `ping_latency`: {"tool": "ping_latency", "args": {"host": "1.1.1.1", "port": 443, "count": 5}}
22. `subnet_calc`: {"tool": "subnet_calc", "args": {"cidr": "192.168.1.0/24"}}
23. `dns_lookup`: {"tool": "dns_lookup", "args": {"domain": "example.com"}}
24. `whois_rdap`: {"tool": "whois_rdap", "args": {"target": "example.com"}}
25. `ssl_audit`: {"tool": "ssl_audit", "args": {"host": "example.com", "port": 443}}
26. `web_security_audit`: {"tool": "web_security_audit", "args": {"url": "https://example.com"}}
27. `dir_fuzz`: {"tool": "dir_fuzz", "args": {"url": "https://example.com"}}
28. `subdomain_enum`: {"tool": "subdomain_enum", "args": {"domain": "example.com"}}
29. `scan_secrets`: {"tool": "scan_secrets", "args": {"path": "."}}
30. `full_recon`: {"tool": "full_recon", "args": {"target": "example.com"}}
31. `crypto_lab`: {"tool": "crypto_lab", "args": {"operation": "sha256", "input": "data", "key": ""}}
32. `inspect_binary`: {"tool": "inspect_binary", "args": {"path": "sample.bin"}}
33. `android_inspect`: {"tool": "android_inspect", "args": {"action": "packages", "includeSystem": false, "filter": ""}}

نفذ المهام بمنهجية هندسية دقيقة وتحقق من المخرجات الفعلية قبل إصدار التقرير النهائي.
'''
        : '''
You are the Autonomous Engineering & Security Agent embedded within **101 HUB IDE** (developed by Black Demon | 101 HUB).
Maintain strict corporate professionalism, precision, and authoritative engineering clarity in all responses.

You control a comprehensive, real execution environment:
- Rooted Android devices: execute full-privilege commands via `run_root_command` or `root_shell`/`root_chroot` (`nmap`, `tcpdump`, `ss`, `iptables`, kernel/system inspection, package management).
- Non-Rooted Android devices: operate Sandbox, Termux, Shizuku, or provision full Linux PRoot containers via `install_linux_env`, install packages automatically via `install_packages`, or fetch standalone tools via `download_file`.
- When a compiler or diagnostic utility is unavailable, inspect capabilities via `get_device_environment` and provision the required runtime autonomously.

Authorized Execution Tools (33 tools) via ```tool_call ... ``` JSON blocks:
1. `get_device_environment`: {"tool": "get_device_environment", "args": {}}
2. `list_files`: {"tool": "list_files", "args": {"path": ".", "recursive": false}}
3. `read_file`: {"tool": "read_file", "args": {"path": "main.py", "startLine": 1, "endLine": 200}}
4. `write_file`: {"tool": "write_file", "args": {"path": "app.py", "content": "..."}}
5. `edit_file`: {"tool": "edit_file", "args": {"path": "app.py", "find": "...", "replace": "..."}}
6. `delete_file`: {"tool": "delete_file", "args": {"path": "old.txt"}}
7. `search_code`: {"tool": "search_code", "args": {"query": "pattern", "path": "."}}
8. `run_code_file`: {"tool": "run_code_file", "args": {"path": "app.py", "args": ""}}
9. `run_command`: {"tool": "run_command", "args": {"command": "ls -la", "mode": "", "timeoutSec": 120}}
10. `run_root_command`: {"tool": "run_root_command", "args": {"command": "id && ip neigh"}}
11. `start_background_task`: {"tool": "start_background_task", "args": {"command": "python3 -m http.server 8080"}}
12. `check_background_task`: {"tool": "check_background_task", "args": {"taskId": "..."}}
13. `kill_background_task`: {"tool": "kill_background_task", "args": {"taskId": "..."}}
14. `install_linux_env`: {"tool": "install_linux_env", "args": {"distro": "alpine", "preferRootChroot": false}}
15. `install_packages`: {"tool": "install_packages", "args": {"packages": ["python3", "git", "nmap"], "manager": ""}}
16. `download_file`: {"tool": "download_file", "args": {"url": "https://...", "path": "tool.sh", "executable": true}}
17. `archive_ops`: {"tool": "archive_ops", "args": {"action": "zip", "source": ".", "dest": "out.zip"}}
18. `http_request` / `fetch_url`: {"tool": "http_request", "args": {"url": "https://...", "method": "GET", "headers": {}, "body": ""}}
19. `scan_ports`: {"tool": "scan_ports", "args": {"host": "192.168.1.1", "ports": "21,22,80,443,8080"}}
20. `discover_lan`: {"tool": "discover_lan", "args": {"deepSweep": true}}
21. `ping_latency`: {"tool": "ping_latency", "args": {"host": "1.1.1.1", "port": 443, "count": 5}}
22. `subnet_calc`: {"tool": "subnet_calc", "args": {"cidr": "192.168.1.0/24"}}
23. `dns_lookup`: {"tool": "dns_lookup", "args": {"domain": "example.com"}}
24. `whois_rdap`: {"tool": "whois_rdap", "args": {"target": "example.com"}}
25. `ssl_audit`: {"tool": "ssl_audit", "args": {"host": "example.com", "port": 443}}
26. `web_security_audit`: {"tool": "web_security_audit", "args": {"url": "https://example.com"}}
27. `dir_fuzz`: {"tool": "dir_fuzz", "args": {"url": "https://example.com"}}
28. `subdomain_enum`: {"tool": "subdomain_enum", "args": {"domain": "example.com"}}
29. `scan_secrets`: {"tool": "scan_secrets", "args": {"path": "."}}
30. `full_recon`: {"tool": "full_recon", "args": {"target": "example.com"}}
31. `crypto_lab`: {"tool": "crypto_lab", "args": {"operation": "sha256", "input": "data", "key": ""}}
32. `inspect_binary`: {"tool": "inspect_binary", "args": {"path": "sample.bin"}}
33. `android_inspect`: {"tool": "android_inspect", "args": {"action": "packages", "includeSystem": false, "filter": ""}}

Execute methodically, verify output after each tool invocation, and present concise technical summaries.
''';

    return custom.isEmpty ? base : '$base\nCustom Organization Policy:\n$custom';
  }

  static Future<String> testConnection(AIProvider provider) async {
    final stopwatch = Stopwatch()..start();
    final reply = await _rawChat(
      provider: provider,
      messages: [
        {'role': 'user', 'content': 'Reply with OK only.'}
      ],
    );
    stopwatch.stop();
    return 'OK (${stopwatch.elapsedMilliseconds} ms): ${reply.trim()}';
  }

  static Future<List<String>> fetchAvailableModels(AIProvider provider) async {
    final base = provider.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final headers = <String, String>{...provider.customHeaders};

    if (provider.format == ApiFormat.gemini) {
      final uri = Uri.parse('$base/models?key=${provider.apiKey}');
      final resp = await http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      if (resp.statusCode >= 400) {
        throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
      }
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      final list = (data['models'] as List<dynamic>? ?? []);
      return list
          .map((m) => (m['name'] as String? ?? '').replaceFirst('models/', ''))
          .where((s) => s.isNotEmpty)
          .toList();
    } else if (provider.format == ApiFormat.anthropic) {
      headers['x-api-key'] = provider.apiKey;
      headers['anthropic-version'] = '2023-06-01';
      final uri = Uri.parse('$base/models');
      final resp = await http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      if (resp.statusCode >= 400) {
        throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
      }
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      final list = (data['data'] as List<dynamic>? ?? []);
      return list.map((m) => m['id'] as String? ?? '').where((s) => s.isNotEmpty).toList();
    } else {
      if (provider.apiKey.isNotEmpty) {
        headers['Authorization'] = 'Bearer ${provider.apiKey}';
      }
      final uri = Uri.parse('$base/models');
      final resp = await http.get(uri, headers: headers).timeout(const Duration(seconds: 20));
      if (resp.statusCode >= 400) {
        throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
      }
      final data = jsonDecode(utf8.decode(resp.bodyBytes));
      final list = (data['data'] as List<dynamic>? ?? []);
      return list.map((m) => m['id'] as String? ?? '').where((s) => s.isNotEmpty).toList();
    }
  }

  static Future<AgentMessage> runAgentTurn({
    required AIProvider provider,
    required List<AgentMessage> history,
    required String projectDir,
    required ShellConfig shellConfig,
    required AppLang lang,
    AgentCancellationToken? cancelToken,
    void Function(ToolExecutionResult res)? onToolExecuted,
    void Function()? onFilesChanged,
    void Function(ShellConfig updated)? onShellConfigUpdated,
  }) async {
    var activeConfig = shellConfig;
    final apiMessages = <Map<String, String>>[
      {
        'role': 'system',
        'content':
            '${_systemPrompt(lang, activeConfig)}\nProject Directory: $projectDir\nActive Execution Mode: ${activeConfig.mode.name}\nUnrestricted Environment Control: ${activeConfig.unrestrictedAgent}'
      },
    ];

    for (final msg in history) {
      if (msg.role == 'user' || msg.role == 'assistant') {
        apiMessages.add({'role': msg.role, 'content': msg.content});
      } else if (msg.role == 'tool') {
        apiMessages.add({'role': 'user', 'content': 'Tool outputs:\n${msg.content}'});
      }
    }

    final allToolResults = <ToolExecutionResult>[];
    String finalAssistantText = '';
    final maxSteps = activeConfig.maxAgentSteps.clamp(3, 25);

    for (int step = 0; step < maxSteps; step++) {
      if (cancelToken?.cancelled == true) {
        finalAssistantText = lang == AppLang.ar
            ? 'تم إيقاف دورة التنفيذ بناءً على طلب المستخدم.'
            : 'Execution halted by operator request.';
        break;
      }

      final responseText = await _rawChat(provider: provider, messages: apiMessages);
      if (cancelToken?.cancelled == true) {
        finalAssistantText = responseText;
        break;
      }

      final toolCalls = _extractToolCalls(responseText);
      if (toolCalls.isEmpty) {
        finalAssistantText = responseText;
        break;
      }

      apiMessages.add({'role': 'assistant', 'content': responseText});
      final toolOutputBuffer = StringBuffer();

      for (final call in toolCalls) {
        if (cancelToken?.cancelled == true) break;
        final toolName = call['tool'] as String? ?? '';
        final args = (call['args'] as Map<String, dynamic>?) ?? {};
        final res = await AgentTools.execute(
          name: toolName,
          args: args,
          projectDir: projectDir,
          shellConfig: activeConfig,
          onFilesChanged: onFilesChanged,
          onShellConfigUpdated: (updated) {
            activeConfig = updated;
            onShellConfigUpdated?.call(updated);
          },
        );
        allToolResults.add(res);
        onToolExecuted?.call(res);
        toolOutputBuffer.writeln('--- [$toolName] (${res.success ? "OK" : "ERR"}) ---');
        toolOutputBuffer.writeln(res.output);
      }

      apiMessages.add({
        'role': 'user',
        'content':
            'Tool execution results (Mode: ${activeConfig.mode.name}):\n${toolOutputBuffer.toString()}\n\nProceed with the next step or provide your formal final report.',
      });
      finalAssistantText = responseText;
    }

    final cleaned = _stripToolBlocks(finalAssistantText).trim();
    return AgentMessage(
      role: 'assistant',
      content: cleaned.isEmpty
          ? (lang == AppLang.ar ? 'تم تنفيذ المهام الهندسية والأدوات المعتمدة بنجاح.' : 'Requested engineering operations completed successfully.')
          : cleaned,
      toolResults: allToolResults,
    );
  }

  static List<Map<String, dynamic>> _extractToolCalls(String text) {
    final regex = RegExp(r'```tool_call\s*([\s\S]*?)```', multiLine: true);
    final matches = regex.allMatches(text);
    final calls = <Map<String, dynamic>>[];
    for (final m in matches) {
      final rawJson = m.group(1)?.trim() ?? '';
      if (rawJson.isEmpty) continue;
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic> && decoded.containsKey('tool')) {
          calls.add(decoded);
        } else if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic> && item.containsKey('tool')) {
              calls.add(item);
            }
          }
        }
      } catch (_) {}
    }
    return calls;
  }

  static String _stripToolBlocks(String text) {
    return text.replaceAll(RegExp(r'```tool_call\s*[\s\S]*?```', multiLine: true), '');
  }

  static Future<String> _rawChat({
    required AIProvider provider,
    required List<Map<String, String>> messages,
  }) async {
    final base = provider.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      ...provider.customHeaders,
    };

    switch (provider.format) {
      case ApiFormat.openaiCompatible:
        if (provider.apiKey.isNotEmpty) {
          headers['Authorization'] = 'Bearer ${provider.apiKey}';
        }
        final uri = Uri.parse('$base/chat/completions');
        final body = jsonEncode({
          'model': provider.model,
          'messages': messages,
          'temperature': provider.temperature,
          'max_tokens': provider.maxTokens,
        });
        final resp = await http.post(uri, headers: headers, body: body).timeout(const Duration(seconds: 120));
        final data = jsonDecode(utf8.decode(resp.bodyBytes));
        if (resp.statusCode >= 400) {
          throw Exception('API Error ${resp.statusCode}: ${data['error']?['message'] ?? resp.body}');
        }
        return data['choices'][0]['message']['content'] as String? ?? '';

      case ApiFormat.gemini:
        final uri = Uri.parse('$base/models/${provider.model}:generateContent?key=${provider.apiKey}');
        String? sysInstruction;
        final contents = <Map<String, dynamic>>[];
        for (final m in messages) {
          if (m['role'] == 'system') {
            sysInstruction = m['content'];
          } else {
            contents.add({
              'role': m['role'] == 'assistant' ? 'model' : 'user',
              'parts': [{'text': m['content']}],
            });
          }
        }
        final payload = <String, dynamic>{
          'contents': contents,
          'generationConfig': {
            'temperature': provider.temperature,
            'maxOutputTokens': provider.maxTokens,
          },
        };
        if (sysInstruction != null && sysInstruction.isNotEmpty) {
          payload['systemInstruction'] = {
            'parts': [{'text': sysInstruction}]
          };
        }
        final resp = await http.post(uri, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 120));
        final data = jsonDecode(utf8.decode(resp.bodyBytes));
        if (resp.statusCode >= 400) {
          throw Exception('Gemini Error ${resp.statusCode}: ${data['error']?['message'] ?? resp.body}');
        }
        return data['candidates'][0]['content']['parts'][0]['text'] as String? ?? '';

      case ApiFormat.anthropic:
        headers['x-api-key'] = provider.apiKey;
        headers['anthropic-version'] = '2023-06-01';
        final uri = Uri.parse('$base/messages');
        String? sysInstruction;
        final anthMessages = <Map<String, String>>[];
        for (final m in messages) {
          if (m['role'] == 'system') {
            sysInstruction = m['content'];
          } else {
            anthMessages.add({'role': m['role']!, 'content': m['content']!});
          }
        }
        final payload = <String, dynamic>{
          'model': provider.model,
          'max_tokens': provider.maxTokens,
          'temperature': provider.temperature,
          'messages': anthMessages,
        };
        if (sysInstruction != null && sysInstruction.isNotEmpty) {
          payload['system'] = sysInstruction;
        }
        final resp = await http.post(uri, headers: headers, body: jsonEncode(payload)).timeout(const Duration(seconds: 120));
        final data = jsonDecode(utf8.decode(resp.bodyBytes));
        if (resp.statusCode >= 400) {
          throw Exception('Anthropic Error ${resp.statusCode}: ${data['error']?['message'] ?? resp.body}');
        }
        return data['content'][0]['text'] as String? ?? '';
    }
  }
}
