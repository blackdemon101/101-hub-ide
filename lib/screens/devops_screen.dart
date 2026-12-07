import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';

class DevOpsScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final VoidCallback onFilesChanged;
  final void Function(String command) onRunInTerminal;
  final void Function(String prompt) onSendToAgent;

  const DevOpsScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onFilesChanged,
    required this.onRunInTerminal,
    required this.onSendToAgent,
  });

  @override
  State<DevOpsScreen> createState() => _DevOpsScreenState();
}

class _DevOpsScreenState extends State<DevOpsScreen> {
  final TextEditingController _sshHostCtrl = TextEditingController(text: '192.168.1.10');
  final TextEditingController _sshUserCtrl = TextEditingController(text: 'root');
  final TextEditingController _sshPortCtrl = TextEditingController(text: '22');
  final TextEditingController _sshCmdCtrl = TextEditingController(text: 'uname -a && uptime');
  String _output = '';
  bool _busy = false;

  Future<void> _writeInfraFile(String name, String content) async {
    final target = File(p.join(widget.projectDir, name));
    await target.parent.create(recursive: true);
    await target.writeAsString(content);
    widget.onFilesChanged();
    if (!mounted) return;
    setState(() => _output = 'Generated configuration file: ${target.path}\n\n$content');
  }

  Future<void> _runQuickExec(String cmd) async {
    setState(() => _busy = true);
    final res = await ShellService.exec(
      command: cmd,
      workingDir: widget.projectDir,
      config: widget.shellConfig,
    );
    if (!mounted) return;
    setState(() {
      _output = res.combinedOutput;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;
    final sshCmd =
        'ssh -p ${_sshPortCtrl.text.trim()} ${_sshUserCtrl.text.trim()}@${_sshHostCtrl.text.trim()} "${_sshCmdCtrl.text.trim()}"';

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SectionBanner(
          title: s.tabDevOps,
          subtitle: s.t(
            'أتمتة الحاويات والبنية السحابية: SSH/SCP، مولدات Dockerfile/Compose/Kubernetes/Nginx/GitHub CI، ومراقبة الخدمات',
            'Infrastructure & Deployment: SSH/SCP Orchestrator, Docker/K8s/Nginx/CI Manifests & Host Telemetry',
          ),
          icon: Icons.dns_outlined,
          palette: pal,
        ),
        const SizedBox(height: 10),
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('منسق SSH و SCP عن بُعد', 'SSH & SCP Remote Orchestrator'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(controller: _sshUserCtrl, decoration: const InputDecoration(labelText: 'User', isDense: true)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: TextField(controller: _sshHostCtrl, decoration: const InputDecoration(labelText: 'Host / IP', isDense: true)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(controller: _sshPortCtrl, decoration: const InputDecoration(labelText: 'Port', isDense: true)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(controller: _sshCmdCtrl, decoration: const InputDecoration(labelText: 'Remote Command', isDense: true)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => widget.onRunInTerminal(sshCmd),
                    icon: const Icon(Icons.terminal, size: 16),
                    label: Text(s.t('تنفيذ عبر الطرفية', 'Execute SSH')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _runQuickExec('ssh-keygen -t ed25519 -N "" -f "${p.join(widget.projectDir, 'id_ed25519')}"'),
                    icon: const Icon(Icons.vpn_key_outlined, size: 16),
                    label: Text(s.t('توليد مفتاح Ed25519', 'Generate Ed25519 Key')),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('قوالب البنية التحتية السحابية القياسية', 'Infrastructure-as-Code Generators'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _writeInfraFile(
                      'Dockerfile',
                      'FROM alpine:3.20\nWORKDIR /app\nCOPY . .\nRUN apk add --no-cache python3 py3-pip\nEXPOSE 8080\nCMD ["python3", "-m", "http.server", "8080"]\n',
                    ),
                    child: const Text('Dockerfile'),
                  ),
                  OutlinedButton(
                    onPressed: () => _writeInfraFile(
                      'docker-compose.yml',
                      'services:\n  app:\n    build: .\n    restart: unless-stopped\n    ports:\n      - "8080:8080"\n    environment:\n      - NODE_ENV=production\n',
                    ),
                    child: const Text('docker-compose.yml'),
                  ),
                  OutlinedButton(
                    onPressed: () => _writeInfraFile(
                      'k8s-deployment.yaml',
                      'apiVersion: apps/v1\nkind: Deployment\nmetadata:\n  name: app-101hub\nspec:\n  replicas: 2\n  selector:\n    matchLabels:\n      app: app-101hub\n  template:\n    metadata:\n      labels:\n        app: app-101hub\n    spec:\n      containers:\n        - name: app\n          image: nginx:alpine\n          ports:\n            - containerPort: 80\n',
                    ),
                    child: const Text('Kubernetes YAML'),
                  ),
                  OutlinedButton(
                    onPressed: () => _writeInfraFile(
                      'nginx.conf',
                      'server {\n    listen 80;\n    server_name example.com;\n    location / {\n        proxy_pass http://127.0.0.1:8080;\n        proxy_set_header Host \$host;\n        proxy_set_header X-Real-IP \$remote_addr;\n    }\n}\n',
                    ),
                    child: const Text('Nginx Proxy'),
                  ),
                  OutlinedButton(
                    onPressed: () => _writeInfraFile(
                      '101hub.service',
                      '[Unit]\nDescription=101 HUB Service\nAfter=network.target\n\n[Service]\nWorkingDirectory=/opt/app\nExecStart=/usr/bin/python3 /opt/app/main.py\nRestart=always\n\n[Install]\nWantedBy=multi-user.target\n',
                    ),
                    child: const Text('Systemd Service'),
                  ),
                  OutlinedButton(
                    onPressed: () => widget.onSendToAgent(
                      s.t(
                        'صمّم بنية DevOps كاملة (Dockerfile + Compose + GitHub Actions CI/CD) لمشروعنا في ${widget.projectDir}',
                        'Design and generate complete Dockerfile, Compose, and CI/CD pipeline for the project in ${widget.projectDir}',
                      ),
                    ),
                    child: Text(s.t('توليد بنية بالوكيل', 'AI Infra Architect')),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('تشخيص الموارد والخدمات المحلية', 'Host Resource & Socket Diagnostics'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: _busy ? null : () => _runQuickExec('uname -a; free -m 2>/dev/null || head -n 6 /proc/meminfo; df -h'),
                    child: Text(s.t('الذاكرة والتخزين', 'Memory & Storage')),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _runQuickExec('ps -A 2>/dev/null | head -n 45'),
                    child: Text(s.t('العمليات النشطة', 'Active Processes')),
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
