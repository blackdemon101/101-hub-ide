import 'dart:async';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/env_manager_service.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';

class PackagesScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final ValueChanged<ShellConfig> onShellConfigChanged;
  final void Function(String prompt) onSendToAgent;

  const PackagesScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onShellConfigChanged,
    required this.onSendToAgent,
  });

  @override
  State<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends State<PackagesScreen> {
  Map<String, dynamic> _deviceInfo = {};
  Map<String, String> _tools = {};
  List<Map<String, dynamic>> _tasks = [];
  final TextEditingController _pkgInputCtrl = TextEditingController();
  final TextEditingController _customUrlCtrl = TextEditingController();
  final TextEditingController _bgCmdCtrl = TextEditingController(text: 'python3 -m http.server 8080');
  String _selectedManager = 'auto';
  bool _busy = false;
  String _statusLog = '';

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  Future<void> _refreshAll() async {
    final info = await ShellService.getDeviceInfo();
    final tools = await EnvManagerService.probeInstalledTools(
      config: widget.shellConfig,
      projectDir: widget.projectDir,
    );
    final tasks = await ShellService.listTasks();
    if (!mounted) return;
    setState(() {
      _deviceInfo = info;
      _tools = tools;
      _tasks = tasks;
    });
  }

  Future<void> _installDistro(DistroProfile distro, bool preferRootChroot) async {
    setState(() {
      _busy = true;
      _statusLog = 'Starting bootstrap for ${distro.name}...';
    });
    try {
      final newCfg = await EnvManagerService.bootstrapLinuxEnvironment(
        distro: distro,
        currentConfig: widget.shellConfig,
        deviceInfo: _deviceInfo,
        preferRootChroot: preferRootChroot,
        customRootfsUrl: _customUrlCtrl.text.trim(),
        onProgress: (msg) {
          if (mounted) {
            setState(() => _statusLog = '$_statusLog\n$msg');
          }
        },
      );
      widget.onShellConfigChanged(newCfg);
      await _refreshAll();
    } catch (e) {
      if (mounted) setState(() => _statusLog = '$_statusLog\nError: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _installPack(List<String> pkgs, {String? manager}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusLog = 'Installing: ${pkgs.join(', ')}...';
    });
    final res = await EnvManagerService.installPackages(
      packages: pkgs,
      config: widget.shellConfig,
      projectDir: widget.projectDir,
      managerOverride: manager == 'auto' ? null : manager,
    );
    if (!mounted) return;
    setState(() {
      _statusLog = res.combinedOutput;
      _busy = false;
    });
    await _refreshAll();
  }

  Future<void> _startBackgroundServer() async {
    final cmd = _bgCmdCtrl.text.trim();
    if (cmd.isEmpty) return;
    final res = await ShellService.startTask(
      command: cmd,
      workingDir: widget.projectDir,
      config: widget.shellConfig,
    );
    if (mounted) {
      setState(() => _statusLog = 'Background task: $res');
      await _refreshAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;
    final hasSu = _deviceInfo['hasSu'] == true;
    final arch = EnvManagerService.normalizeArch(_deviceInfo['abi'] as String? ?? 'arm64-v8a');

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SectionBanner(
          title: s.tabPackages,
          subtitle: s.t(
            'دعم شامل للهواتف المروتة وغير المروتة: PRoot Linux، Root Chroot، Termux، Shizuku، ومدير الحزم والخوادم الخلفية',
            'Universal Root & Non-Root support: PRoot Linux, Root Chroot, Termux, Shizuku, Package Store & Daemons',
          ),
          icon: Icons.layers_outlined,
          palette: pal,
          trailing: [
            IconButton(icon: const Icon(Icons.refresh), onPressed: _refreshAll),
          ],
        ),
        const SizedBox(height: 10),
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('وضع التنفيذ النشط (Root / Non-Root)', 'Active Execution Mode'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ShellMode.values.map((m) {
                  final selected = widget.shellConfig.mode == m;
                  final isRoot = m == ShellMode.rootShell || m == ShellMode.rootChroot;
                  return ChoiceChip(
                    selected: selected,
                    selectedColor: isRoot ? pal.danger : pal.accent,
                    label: Text(
                      m.name,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: selected ? (isRoot ? Colors.white : pal.onAccent) : Colors.white,
                      ),
                    ),
                    onSelected: (_) {
                      widget.onShellConfigChanged(widget.shellConfig.copyWith(mode: m));
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Text(
                'Arch: $arch | Root: $hasSu (${_deviceInfo['rootManager'] ?? 'None'}) | Termux: ${_deviceInfo['hasTermuxBin']} | Shizuku: ${_deviceInfo['shizukuInstalled']}',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: Colors.white60),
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
              Text(s.t('تثبيت نظام Linux كامل بنقرة واحدة', 'One-Click Linux Container Bootstrapper'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              TextField(
                controller: _customUrlCtrl,
                decoration: InputDecoration(
                  hintText: s.t('رابط RootFS .tar.gz مخصص (اختياري)', 'Optional custom RootFS .tar.gz URL'),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              ...EnvManagerService.distros.map((d) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: pal.surfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: pal.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 2),
                        Text(s.isAr ? d.descriptionAr : d.descriptionEn, style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: _busy ? null : () => _installDistro(d, false),
                              icon: const Icon(Icons.download, size: 16),
                              label: Text(s.t('تثبيت PRoot (بدون Root)', 'Install PRoot (Non-Root)')),
                            ),
                            if (hasSu)
                              OutlinedButton.icon(
                                onPressed: _busy ? null : () => _installDistro(d, true),
                                icon: Icon(Icons.admin_panel_settings, size: 16, color: pal.danger),
                                label: Text(s.t('تثبيت Root Chroot', 'Install Root Chroot')),
                              ),
                          ],
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 10),
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('متجر الحزم وحزم التطوير الجاهزة', 'Package Store & Curated Packs'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: Text(s.t('حزمة البرمجة الكاملة', 'Core Dev Pack (py/node/gcc/git)')),
                    onPressed: () => _installPack(['python3', 'py3-pip', 'nodejs', 'npm', 'gcc', 'g++', 'make', 'git', 'curl']),
                  ),
                  ActionChip(
                    label: Text(s.t('حزمة الأمن السيبراني', 'Cyber Pack (nmap/tcpdump/openssl)')),
                    onPressed: () => _installPack(['nmap', 'tcpdump', 'openssl', 'whois', 'bind-tools', 'netcat-openbsd', 'socat', 'curl']),
                  ),
                  ActionChip(
                    label: Text(s.t('حزمة الويب وقواعد البيانات', 'Web & DB Pack (php/sqlite3/nginx)')),
                    onPressed: () => _installPack(['php', 'sqlite', 'nginx', 'redis']),
                  ),
                  ActionChip(
                    label: Text(s.t('لغات حديثة (Go / Rust)', 'Go & Rust Pack')),
                    onPressed: () => _installPack(['go', 'rust', 'cargo']),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  DropdownButton<String>(
                    value: _selectedManager,
                    dropdownColor: pal.surfaceAlt,
                    items: const [
                      DropdownMenuItem(value: 'auto', child: Text('Auto')),
                      DropdownMenuItem(value: 'apk', child: Text('apk')),
                      DropdownMenuItem(value: 'apt', child: Text('apt')),
                      DropdownMenuItem(value: 'pkg', child: Text('pkg')),
                      DropdownMenuItem(value: 'pip', child: Text('pip3')),
                      DropdownMenuItem(value: 'npm', child: Text('npm')),
                      DropdownMenuItem(value: 'cargo', child: Text('cargo')),
                      DropdownMenuItem(value: 'go', child: Text('go')),
                    ],
                    onChanged: (v) => setState(() => _selectedManager = v ?? 'auto'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _pkgInputCtrl,
                      decoration: InputDecoration(
                        hintText: s.t('أسماء الحزم مفصولة بمسافة...', 'Packages (space separated)...'),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _installPack(
                              _pkgInputCtrl.text.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList(),
                              manager: _selectedManager,
                            ),
                    child: Text(s.t('تثبيت', 'Install')),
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
              Text(s.t('الأدوات والمترجمات المكتشفة في البيئة', 'Detected Toolchains & Binaries'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _tools.entries.map((e) {
                  final ok = e.value.isNotEmpty;
                  return StatusPill(
                    label: e.key,
                    color: ok ? pal.success : Colors.white30,
                    icon: ok ? Icons.check : Icons.close,
                  );
                }).toList(),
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
              Text(s.t('إدارة الخوادم والمهام الخلفية', 'Background Servers & Daemons'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _bgCmdCtrl,
                      decoration: const InputDecoration(isDense: true, labelText: 'Daemon / Server Command'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _startBackgroundServer,
                    icon: const Icon(Icons.play_arrow, size: 17),
                    label: Text(s.t('تشغيل', 'Start')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_tasks.isEmpty)
                Text(s.t('لا توجد مهام خلفية حاليًا.', 'No active background tasks.'), style: const TextStyle(fontSize: 12, color: Colors.white54))
              else
                ..._tasks.map((t) => ListTile(
                      dense: true,
                      title: Text('${t['id']}: ${t['command']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                      subtitle: Text('mode=${t['mode']} | finished=${t['finished']} | exit=${t['exitCode']}'),
                      trailing: IconButton(
                        icon: Icon(Icons.stop_circle, color: pal.danger),
                        onPressed: () async {
                          await ShellService.killTask(t['id'].toString());
                          _refreshAll();
                        },
                      ),
                    )),
            ],
          ),
        ),
        if (_busy) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(color: pal.accent),
        ],
        if (_statusLog.isNotEmpty) ...[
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
              child: SelectableText(_statusLog, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ],
      ],
    );
  }
}
