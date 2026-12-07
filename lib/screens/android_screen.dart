import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';

class AndroidScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final void Function(String prompt) onSendToAgent;

  const AndroidScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onSendToAgent,
  });

  @override
  State<AndroidScreen> createState() => _AndroidScreenState();
}

class _AndroidScreenState extends State<AndroidScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic> _deviceInfo = {};
  Map<String, dynamic> _stats = {};
  List<Map<String, dynamic>> _packages = [];
  bool _includeSystem = false;
  bool _loadingPkgs = false;
  String _pkgSearch = '';
  String _logcatOutput = '';
  String _logLevel = 'E';
  String _propsOutput = '';
  String _apkInspection = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _refreshDevice();
    _loadPackages();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refreshDevice() async {
    final info = await ShellService.getDeviceInfo();
    final stats = await ShellService.readSystemStats();
    if (!mounted) return;
    setState(() {
      _deviceInfo = info;
      _stats = stats;
    });
  }

  Future<void> _loadPackages() async {
    setState(() => _loadingPkgs = true);
    final pkgs = await ShellService.getInstalledPackages(includeSystem: _includeSystem);
    if (!mounted) return;
    setState(() {
      _packages = pkgs;
      _loadingPkgs = false;
    });
  }

  Future<void> _inspectPackageDetails(Map<String, dynamic> pkg) async {
    final apkPath = pkg['apkPath'] as String? ?? '';
    final pkgName = pkg['packageName'] as String? ?? '';
    setState(() => _busy = true);
    final apkInfo = apkPath.isNotEmpty ? await ShellService.inspectApkNative(apkPath) : {};
    final dumpsysRes = await ShellService.exec(
      command: 'dumpsys package "$pkgName" 2>/dev/null | head -n 90',
      workingDir: widget.projectDir,
      config: widget.shellConfig,
      overrideMode: _deviceInfo['hasSu'] == true ? ShellMode.rootShell : widget.shellConfig.mode,
    );
    if (!mounted) return;
    setState(() => _busy = false);

    final pretty = const JsonEncoder.withIndent('  ').convert({
      'package': pkg,
      'apkAnalysis': apkInfo,
    });

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: widget.palette.surface,
        title: Text('${pkg['appName']} ($pkgName)', style: const TextStyle(fontSize: 15)),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                '$pretty\n\n=== DUMPSYS ===\n${dumpsysRes.combinedOutput}',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
              ),
            ),
          ),
        ),
        actions: [
          if (apkPath.isNotEmpty)
            TextButton(
              onPressed: () async {
                final dest = p.join(widget.projectDir, '$pkgName.apk');
                try {
                  await File(apkPath).copy(dest);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Extracted APK to $dest')));
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Extract error: $e')));
                  }
                }
              },
              child: Text(widget.s.t('استخراج APK للمشروع', 'Extract APK')),
            ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.onSendToAgent(
                widget.s.t(
                  'حلل تطبيق أندرويد التالي وصلاحياته ومكوناته من الناحية الأمنية والتقنية:\n\n$pretty',
                  'Analyze this Android app, its permissions, and exported components:\n\n$pretty',
                ),
              );
            },
            child: Text(widget.s.analyzeWithAgent),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.s.close)),
        ],
      ),
    );
  }

  Future<void> _fetchLogcat() async {
    setState(() => _busy = true);
    final hasSu = _deviceInfo['hasSu'] == true;
    final res = await ShellService.exec(
      command: 'logcat -d -t 150 *:$_logLevel',
      workingDir: widget.projectDir,
      config: widget.shellConfig,
      overrideMode: hasSu ? ShellMode.rootShell : widget.shellConfig.mode,
    );
    if (!mounted) return;
    setState(() {
      _logcatOutput = res.combinedOutput.isEmpty
          ? 'No logcat entries readable in current mode. Root or Shizuku/ADB grants system-wide logcat.'
          : res.combinedOutput;
      _busy = false;
    });
  }

  Future<void> _loadProps() async {
    setState(() => _busy = true);
    final hasSu = _deviceInfo['hasSu'] == true;
    final res = await ShellService.exec(
      command: 'getprop | sort; echo "=== MOUNTS ==="; mount | head -n 30; echo "=== PROCESSES ==="; ps -A 2>/dev/null | head -n 50',
      workingDir: widget.projectDir,
      config: widget.shellConfig,
      overrideMode: hasSu ? ShellMode.rootShell : widget.shellConfig.mode,
    );
    if (!mounted) return;
    setState(() {
      _propsOutput = res.combinedOutput;
      _busy = false;
    });
  }

  Future<void> _pickAndInspectApk() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any);
    if (res == null || res.files.single.path == null) return;
    setState(() => _busy = true);
    final info = await ShellService.inspectApkNative(res.files.single.path!);
    if (!mounted) return;
    setState(() {
      _apkInspection = const JsonEncoder.withIndent('  ').convert(info);
      _busy = false;
    });
  }

  String _fmtBytes(dynamic bytes) {
    final b = (bytes as num?)?.toDouble() ?? 0;
    if (b <= 0) return '0 B';
    if (b > 1024 * 1024 * 1024) return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    return '${(b / (1024 * 1024)).toStringAsFixed(0)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;
    final hasRoot = _deviceInfo['hasSu'] == true;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SectionBanner(
            title: s.tabAndroid,
            subtitle: s.t(
              'إدارة حزم أندرويد • فحص APK • Logcat الحي • خصائص النظام والـ Root/Shizuku/Non-Root',
              'Package Inspector • Static APK Analyzer • Live Logcat • System & Root/Shizuku Props',
            ),
            icon: Icons.android,
            palette: pal,
            trailing: [
              StatusPill(
                label: hasRoot ? '${_deviceInfo['rootManager']} ROOT' : 'NON-ROOT',
                color: hasRoot ? pal.success : pal.info,
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: pal.accent,
          labelColor: pal.accent,
          tabs: [
            Tab(text: s.t('التطبيقات والحزم', 'Apps & Packages')),
            Tab(text: s.t('محلل APK', 'APK Inspector')),
            Tab(text: 'Logcat'),
            Tab(text: s.t('النظام والعتاد', 'Device & Props')),
          ],
        ),
        if (_busy) LinearProgressIndicator(minHeight: 2, color: pal.accent),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _buildPackagesTab(s, pal),
              _buildApkTab(s, pal),
              _buildLogcatTab(s, pal),
              _buildSystemTab(s, pal),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPackagesTab(S s, IdePalette pal) {
    final filtered = _packages.where((e) {
      if (_pkgSearch.isEmpty) return true;
      final q = _pkgSearch.toLowerCase();
      return e['packageName'].toString().toLowerCase().contains(q) ||
          e['appName'].toString().toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: s.t('بحث باسم التطبيق أو الحزمة...', 'Search package or app name...'),
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _pkgSearch = v),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(s.t('النظام', 'System'), style: const TextStyle(fontSize: 11.5)),
                selected: _includeSystem,
                onSelected: (v) {
                  _includeSystem = v;
                  _loadPackages();
                },
              ),
              IconButton(icon: const Icon(Icons.refresh), onPressed: _loadPackages),
            ],
          ),
        ),
        Expanded(
          child: _loadingPkgs
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final pkg = filtered[idx];
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        pkg['isSystem'] == true ? Icons.settings_applications : Icons.apps,
                        color: pkg['isSystem'] == true ? Colors.white54 : pal.accent,
                      ),
                      title: Text('${pkg['appName']} (${pkg['versionName']})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${pkg['packageName']} • SDK ${pkg['targetSdk']} • ${pkg['permissionsCount']} perms',
                        style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.white60),
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => _inspectPackageDetails(pkg),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildApkTab(S s, IdePalette pal) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              FilledButton.icon(
                onPressed: _pickAndInspectApk,
                icon: const Icon(Icons.upload_file),
                label: Text(s.t('اختيار وتحليل ملف APK', 'Pick & Inspect APK')),
              ),
              const SizedBox(width: 8),
              if (_apkInspection.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => widget.onSendToAgent(
                    s.t('قم بمراجعة أمنية عميقة لتقرير الـ APK التالي:\n\n$_apkInspection', 'Perform a security review of this APK report:\n\n$_apkInspection'),
                  ),
                  icon: const Icon(Icons.auto_awesome, size: 17),
                  label: Text(s.analyzeWithAgent),
                ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            color: Colors.black,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  _apkInspection.isEmpty
                      ? 'Pick any .apk file to inspect Manifest flags (debuggable/allowBackup), exported components, permissions, DEX files, and native .so libraries.'
                      : _apkInspection,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLogcatTab(S s, IdePalette pal) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              DropdownButton<String>(
                value: _logLevel,
                dropdownColor: pal.surfaceAlt,
                items: const [
                  DropdownMenuItem(value: 'V', child: Text('Verbose (V)')),
                  DropdownMenuItem(value: 'D', child: Text('Debug (D)')),
                  DropdownMenuItem(value: 'I', child: Text('Info (I)')),
                  DropdownMenuItem(value: 'W', child: Text('Warn (W)')),
                  DropdownMenuItem(value: 'E', child: Text('Error (E)')),
                ],
                onChanged: (v) => setState(() => _logLevel = v ?? 'E'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _fetchLogcat,
                icon: const Icon(Icons.download, size: 17),
                label: Text(s.t('قراءة Logcat', 'Fetch Logcat')),
              ),
              const Spacer(),
              if (_logcatOutput.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => widget.onSendToAgent(
                    s.t('حلل سجلات Logcat التالية واكتشف سبب الأخطاء أو الانهيارات:\n\n$_logcatOutput', 'Analyze these Android Logcat logs:\n\n$_logcatOutput'),
                  ),
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: Text(s.t('تحليل بالوكيل', 'AI Triage')),
                ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            color: Colors.black,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  _logcatOutput.isEmpty ? 'Tap "Fetch Logcat" to dump Android logs.' : _logcatOutput,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSystemTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(s.t('معلومات الجهاز والعتاد', 'Hardware & OS Telemetry'), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _refreshDevice),
                ],
              ),
              const SizedBox(height: 6),
              Text('Device: ${_deviceInfo['manufacturer']} ${_deviceInfo['model']} (${_deviceInfo['device']})', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Android: ${_deviceInfo['release']} (SDK ${_deviceInfo['sdkInt']}) • Patch: ${_deviceInfo['securityPatch']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('ABI: ${_deviceInfo['abi']} • Cores: ${_deviceInfo['cpuCores']} • SELinux: ${_deviceInfo['selinux']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('RAM: ${_fmtBytes(_stats['availRamBytes'])} free / ${_fmtBytes(_stats['totalRamBytes'])}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Storage: ${_fmtBytes(_stats['availStorageBytes'])} free / ${_fmtBytes(_stats['totalStorageBytes'])}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Battery: ${_stats['batteryPct']}% (${_stats['batteryTempC']}°C) Charging: ${_stats['batteryCharging']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Wi-Fi IP: ${_deviceInfo['wifiIp']} | SSID: ${_deviceInfo['wifiSsid']} | Link: ${_deviceInfo['wifiLinkSpeed']} Mbps', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              Text('Root: ${_deviceInfo['hasSu']} (${_deviceInfo['rootManager']}) | BusyBox: ${_deviceInfo['hasBusybox']} | Termux: ${_deviceInfo['hasTermuxBin']} | Shizuku: ${_deviceInfo['shizukuInstalled']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _loadProps,
          icon: const Icon(Icons.memory),
          label: Text(s.t('جلب خصائص النظام ونقاط التحميل والعمليات', 'Dump getprop, mounts & processes')),
        ),
        if (_propsOutput.isNotEmpty) ...[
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
              child: SelectableText(_propsOutput, style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5)),
            ),
          ),
        ],
      ],
    );
  }
}
