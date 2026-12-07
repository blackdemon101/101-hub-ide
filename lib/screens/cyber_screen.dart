import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/cyber_engine.dart';
import '../services/env_manager_service.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';
import 'cyber_arsenal_data.dart';

class CyberScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final void Function(String prompt) onSendToAgent;
  final void Function(String command) onRunInTerminal;

  const CyberScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onSendToAgent,
    required this.onRunInTerminal,
  });

  @override
  State<CyberScreen> createState() => _CyberScreenState();
}

class _CyberScreenState extends State<CyberScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _targetCtrl = TextEditingController(text: 'example.com');
  final TextEditingController _lanTargetCtrl = TextEditingController(text: '192.168.1.1');
  final TextEditingController _portsCtrl = TextEditingController(
    text: '21,22,23,25,53,80,110,139,443,445,3306,3389,5432,5555,6379,8080,8443',
  );
  final TextEditingController _wolMacCtrl = TextEditingController(text: 'AA:BB:CC:DD:EE:FF');
  final TextEditingController _cryptoCtrl = TextEditingController();
  final TextEditingController _cryptoKeyCtrl = TextEditingController();
  final TextEditingController _fuzzPathsCtrl = TextEditingController(
    text: CyberEngine.defaultDirWordlist.take(18).join(','),
  );
  final TextEditingController _aiMissionCtrl = TextEditingController();

  bool _busy = false;
  String _statusLine = '';
  String _output = '101 HUB Cybersecurity & Intelligence Engine Initialized (Root & Non-Root).';
  bool _hasRoot = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 7, vsync: this);
    _checkRoot();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _checkRoot() async {
    final info = await ShellService.getDeviceInfo();
    if (mounted) {
      setState(() => _hasRoot = info['hasSu'] == true);
    }
  }

  Future<void> _runTask(String status, Future<String> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusLine = status;
      _output = '[$status]\nExecuting...';
    });
    try {
      final result = await action();
      if (mounted) setState(() => _output = result);
    } catch (e) {
      if (mounted) setState(() => _output = 'Execution Fault: $e');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusLine = '';
        });
      }
    }
  }

  Future<void> _sendWakeOnLan() async {
    final macStr = _wolMacCtrl.text.trim().replaceAll(RegExp(r'[:-]'), '');
    if (macStr.length != 12) {
      setState(() => _output = 'Invalid MAC address syntax. Expected AA:BB:CC:DD:EE:FF');
      return;
    }
    await _runTask('Dispatching Wake-on-LAN Frame', () async {
      final macBytes = List<int>.generate(6, (i) => int.parse(macStr.substring(i * 2, i * 2 + 2), radix: 16));
      final packet = BytesBuilder();
      for (int i = 0; i < 6; i++) {
        packet.addByte(0xFF);
      }
      for (int i = 0; i < 16; i++) {
        packet.add(macBytes);
      }
      final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      final sent = socket.send(packet.toBytes(), InternetAddress('255.255.255.255'), 9);
      socket.close();
      return 'Dispatched Wake-on-LAN magic packet ($sent bytes) to ${_wolMacCtrl.text.trim()} via UDP/9.';
    });
  }

  Future<void> _inspectLocalFileForensics() async {
    final res = await FilePicker.platform.pickFiles();
    if (res == null || res.files.single.path == null) return;
    final path = res.files.single.path!;
    await _runTask('Executing Binary Forensic Analysis', () => CyberEngine.inspectBinaryFile(path));
  }

  Future<void> _readProcNetSockets() async {
    await _runTask('Decoding Kernel Socket Tables (/proc/net)', () async {
      final tcpRes = await ShellService.exec(
        command: 'cat /proc/net/tcp 2>/dev/null',
        workingDir: widget.projectDir,
        config: widget.shellConfig,
      );
      final udpRes = await ShellService.exec(
        command: 'cat /proc/net/udp 2>/dev/null',
        workingDir: widget.projectDir,
        config: widget.shellConfig,
      );
      final ssRes = await ShellService.exec(
        command: 'ss -tunap 2>/dev/null || netstat -tunap 2>/dev/null',
        workingDir: widget.projectDir,
        config: widget.shellConfig,
      );
      final sb = StringBuffer();
      if (tcpRes.stdout.isNotEmpty) {
        sb.writeln(CyberEngine.parseProcNetSockets(tcpRes.stdout, proto: 'TCP'));
      }
      if (udpRes.stdout.isNotEmpty) {
        sb.writeln(CyberEngine.parseProcNetSockets(udpRes.stdout, proto: 'UDP'));
      }
      if (ssRes.combinedOutput.isNotEmpty) {
        sb.writeln('\n=== Native ss / netstat ===\n${ssRes.combinedOutput}');
      }
      final out = sb.toString().trim();
      return out.isEmpty
          ? 'Socket tables restricted in ${widget.shellConfig.modeDisplayName} mode. Switch to Root mode on rooted devices.'
          : out;
    });
  }

  Future<void> _saveOutputAsReport() async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final file = File(p.join(widget.projectDir, 'security_report_$ts.md'));
    await file.writeAsString(_output);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(widget.s.t('تم تصدير التقرير: ${p.basename(file.path)}', 'Exported report: ${p.basename(file.path)}'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SectionBanner(
            title: s.cyberTitle,
            subtitle: s.t(
              'الشبكات والمنافذ • الويب و SSL • OSINT • التشفير والـ JWT • التحليل الجنائي • قوائم OWASP • الترسانة والوكيل',
              'Network & Sockets • Web/SSL • DNS/OSINT • Crypto/JWT • Forensics • OWASP Audits • Tool Arsenal',
            ),
            icon: Icons.security,
            palette: pal,
            trailing: [
              StatusPill(
                label: _hasRoot ? 'ROOT READY' : 'NON-ROOT',
                color: pal.accent,
                icon: _hasRoot ? Icons.verified_user : Icons.shield_outlined,
              ),
            ],
          ),
        ),
        Container(
          color: pal.surface,
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: pal.accent,
            labelColor: pal.accent,
            unselectedLabelColor: const Color(0xFF71717A),
            tabs: [
              Tab(icon: const Icon(Icons.radar, size: 16), text: s.t('الشبكة والمقابس', 'Network & Sockets')),
              Tab(icon: const Icon(Icons.http, size: 16), text: s.t('الويب و SSL', 'Web & SSL')),
              Tab(icon: const Icon(Icons.dns_outlined, size: 16), text: s.t('DNS و OSINT', 'DNS & OSINT')),
              Tab(icon: const Icon(Icons.enhanced_encryption_outlined, size: 16), text: s.t('التشفير و JWT', 'Crypto & JWT')),
              Tab(icon: const Icon(Icons.memory, size: 16), text: s.t('التحليل الجنائي', 'Forensics')),
              Tab(icon: const Icon(Icons.checklist, size: 16), text: s.t('قوائم OWASP', 'OWASP & Hardening')),
              Tab(icon: const Icon(Icons.handyman_outlined, size: 16), text: s.t('الترسانة والعمليات', 'Arsenal & AI')),
            ],
          ),
        ),
        SizedBox(
          height: 262,
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildNetworkTab(s, pal),
              _buildWebTab(s, pal),
              _buildOsintTab(s, pal),
              _buildCryptoTab(s, pal),
              _buildForensicsTab(s, pal),
              _buildComplianceTab(s, pal),
              _buildArsenalTab(s, pal),
            ],
          ),
        ),
        if (_busy)
          Column(
            children: [
              LinearProgressIndicator(minHeight: 2, color: pal.accent),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                child: Row(
                  children: [
                    Text(_statusLine, style: TextStyle(fontSize: 11, color: pal.accent)),
                  ],
                ),
              ),
            ],
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: pal.surface,
            border: Border.symmetric(horizontal: BorderSide(color: pal.border)),
          ),
          child: Row(
            children: [
              Icon(Icons.terminal, size: 15, color: pal.accent),
              const SizedBox(width: 6),
              Text(
                s.t('مخرجات التحليل الأمني', 'Security Diagnostics Console'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              IconButton(
                tooltip: s.t('نسخ', 'Copy'),
                icon: const Icon(Icons.copy_all, size: 17),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _output));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.copyOutput)));
                },
              ),
              IconButton(
                tooltip: s.t('تصدير التقرير', 'Export Report'),
                icon: const Icon(Icons.save_alt, size: 17),
                onPressed: _saveOutputAsReport,
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => widget.onSendToAgent(
                  s.t(
                    'بصفتك محلل أمن سيبراني أول، راجع المخرجات الأمنية التالية، وحدد المخاطر وتقييم الخطورة، وقدّم خطة معالجة تقنية رسمية:\n\n$_output',
                    'As a Principal Security Engineer, triage these telemetry results, classify risks, and outline technical remediation steps:\n\n$_output',
                  ),
                ),
                icon: const Icon(Icons.auto_awesome, size: 14),
                label: Text(s.analyzeWithAgent, style: const TextStyle(fontSize: 11)),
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
                  _output,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11.8, height: 1.4, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNetworkTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  controller: _lanTargetCtrl,
                  decoration: const InputDecoration(labelText: 'Target IP / Host', isDense: true),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  controller: _portsCtrl,
                  decoration: const InputDecoration(labelText: 'Ports (e.g. 22,80,1-1024)', isDense: true),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ActionChip(
              label: const Text('Top 20', style: TextStyle(fontSize: 11)),
              onPressed: () => _portsCtrl.text = '21,22,23,25,53,80,110,135,139,143,443,445,993,995,1723,3306,3389,5555,8080,8443',
            ),
            ActionChip(
              label: const Text('Web & DB', style: TextStyle(fontSize: 11)),
              onPressed: () => _portsCtrl.text = '80,443,3000,3306,5000,5432,6379,8000,8080,8443,9000,9200,27017',
            ),
            ActionChip(
              label: const Text('1-1024', style: TextStyle(fontSize: 11)),
              onPressed: () => _portsCtrl.text = '1-1024',
            ),
            ActionChip(
              label: const Text('TCP Latency', style: TextStyle(fontSize: 11)),
              onPressed: () => _runTask('TCP Latency Benchmark', () => CyberEngine.tcpPingBenchmark(_lanTargetCtrl.text.trim(), 80)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        s.t('استكشاف الشبكة المحلية', 'LAN Discovery'),
                        () => CyberEngine.discoverLan(shellConfig: widget.shellConfig, projectDir: widget.projectDir),
                      ),
              icon: const Icon(Icons.wifi_find, size: 16),
              label: Text(s.discoverLan),
            ),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        s.t('فحص المنافذ والخدمات', 'Port & Service Audit'),
                        () => CyberEngine.scanPorts(
                          host: _lanTargetCtrl.text.trim(),
                          ports: CyberEngine.parsePortSpec(_portsCtrl.text),
                        ),
                      ),
              icon: const Icon(Icons.radar, size: 16),
              label: Text(s.scanPorts),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _readProcNetSockets,
              icon: const Icon(Icons.cable, size: 16),
              label: Text(s.t('مقابس النظام الحية', 'Active Sockets')),
            ),
            if (_hasRoot)
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _runTask(
                          'Privileged Root Network Audit',
                          () async {
                            final host = _lanTargetCtrl.text.trim();
                            final res = await ShellService.exec(
                              command: 'if command -v nmap >/dev/null 2>&1; then nmap -sS -sV -O "$host"; else ip addr; ip route; iptables -L -n 2>/dev/null; fi',
                              workingDir: widget.projectDir,
                              config: widget.shellConfig,
                              overrideMode: ShellMode.rootShell,
                            );
                            return res.combinedOutput;
                          },
                        ),
                icon: const Icon(Icons.admin_panel_settings, size: 16),
                label: Text(s.t('فحص Root العميق', 'Root Deep Scan')),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  controller: _wolMacCtrl,
                  decoration: const InputDecoration(labelText: 'Wake-on-LAN MAC Address', isDense: true),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _busy ? null : _sendWakeOnLan,
              child: const Text('Dispatch WoL'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWebTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _targetCtrl,
            decoration: const InputDecoration(labelText: 'Target Domain or URL (e.g. https://example.com)', isDense: true),
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _fuzzPathsCtrl,
            decoration: const InputDecoration(labelText: 'Enumeration Paths (comma-separated)', isDense: true),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        s.t('تدقيق ترويسات HTTP وسطح الهجوم', 'Web Security & Surface Audit'),
                        () => CyberEngine.httpSecurityAudit(_targetCtrl.text.trim()),
                      ),
              icon: const Icon(Icons.security, size: 16),
              label: Text(s.t('تدقيق HTTP', 'HTTP Audit')),
            ),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        s.t('تدقيق شهادة SSL/TLS', 'SSL/TLS Audit'),
                        () => CyberEngine.sslAudit(_targetCtrl.text.trim()),
                      ),
              icon: const Icon(Icons.lock_outline, size: 16),
              label: Text(s.t('فحص SSL/TLS', 'SSL/TLS Audit')),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () {
                      final paths = _fuzzPathsCtrl.text
                          .split(',')
                          .map((e) => e.trim())
                          .where((e) => e.isNotEmpty)
                          .toList();
                      _runTask(
                        s.t('استكشاف المسارات الحساسة', 'Path Enumeration'),
                        () => CyberEngine.dirFuzz(_targetCtrl.text.trim(), customPaths: paths.isEmpty ? null : paths),
                      );
                    },
              icon: const Icon(Icons.folder_off_outlined, size: 16),
              label: Text(s.t('فحص المسارات', 'Dir Enum')),
            ),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        s.t('تنفيذ التقرير الأمني الشامل', 'Full Automated Security Pipeline'),
                        () => CyberEngine.runFullReconPipeline(
                          target: _targetCtrl.text.trim(),
                          shellConfig: widget.shellConfig,
                          projectDir: widget.projectDir,
                        ),
                      ),
              icon: const Icon(Icons.assessment_outlined, size: 16),
              label: Text(s.t('تقرير استطلاع شامل', 'Full Recon Report')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOsintTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _targetCtrl,
            decoration: const InputDecoration(labelText: 'Domain or IP Address', isDense: true),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        'DNS-over-HTTPS Lookup',
                        () => CyberEngine.dnsLookup(_targetCtrl.text.trim()),
                      ),
              icon: const Icon(Icons.dns, size: 16),
              label: Text(s.t('سجلات DNS و DMARC', 'DNS & DMARC')),
            ),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        'RDAP / WHOIS / ASN Intelligence',
                        () => CyberEngine.rdapWhoisLookup(_targetCtrl.text.trim()),
                      ),
              icon: const Icon(Icons.public, size: 16),
              label: Text(s.t('RDAP و GeoIP و ASN', 'RDAP & ASN')),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        'Certificate Transparency Subdomains',
                        () => CyberEngine.subdomainEnum(_targetCtrl.text.trim()),
                      ),
              icon: const Icon(Icons.account_tree_outlined, size: 16),
              label: Text(s.t('النطاقات الفرعية', 'Subdomains (crt.sh)')),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask(
                        s.t('تدقيق الشيفرة والأسرار المسربة (SAST)', 'Workspace SAST & Secret Audit'),
                        () => CyberEngine.scanDirectoryForSecrets(widget.projectDir),
                      ),
              icon: const Icon(Icons.key_off_outlined, size: 16),
              label: Text(s.t('تدقيق أسرار المشروع', 'Workspace SAST')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCryptoTab(S s, IdePalette pal) {
    void runOp(String op) {
      setState(() {
        _output = CyberEngine.cryptoLab(op, _cryptoCtrl.text, key: _cryptoKeyCtrl.text);
      });
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _cryptoCtrl,
            maxLines: 2,
            decoration: const InputDecoration(hintText: 'Payload / Digest / Base64 / Base32 / Hex / JWT / Password...', isDense: true),
          ),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _cryptoKeyCtrl,
            decoration: const InputDecoration(hintText: 'Key / Secret (HMAC, XOR, RC4, Vigenere, JWT HS256)', isDense: true),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ActionChip(label: const Text('MD5'), onPressed: () => runOp('md5')),
            ActionChip(label: const Text('SHA-1'), onPressed: () => runOp('sha1')),
            ActionChip(label: const Text('SHA-256'), onPressed: () => runOp('sha256')),
            ActionChip(label: const Text('SHA-512'), onPressed: () => runOp('sha512')),
            ActionChip(label: const Text('CRC32'), onPressed: () => runOp('crc32')),
            ActionChip(label: const Text('FNV-1a'), onPressed: () => runOp('fnv1a')),
            ActionChip(label: const Text('HMAC-256'), onPressed: () => runOp('hmac_sha256')),
            ActionChip(label: const Text('HMAC-512'), onPressed: () => runOp('hmac_sha512')),
            ActionChip(label: const Text('B64 Enc'), onPressed: () => runOp('b64_enc')),
            ActionChip(label: const Text('B64 Dec'), onPressed: () => runOp('b64_dec')),
            ActionChip(label: const Text('B32 Enc'), onPressed: () => runOp('b32_enc')),
            ActionChip(label: const Text('B32 Dec'), onPressed: () => runOp('b32_dec')),
            ActionChip(label: const Text('Hex Enc'), onPressed: () => runOp('hex_enc')),
            ActionChip(label: const Text('Hex Dec'), onPressed: () => runOp('hex_dec')),
            ActionChip(label: const Text('Bin Enc'), onPressed: () => runOp('bin_enc')),
            ActionChip(label: const Text('Bin Dec'), onPressed: () => runOp('bin_dec')),
            ActionChip(label: const Text('ROT13'), onPressed: () => runOp('rot13')),
            ActionChip(label: const Text('ROT47'), onPressed: () => runOp('rot47')),
            ActionChip(label: const Text('Atbash'), onPressed: () => runOp('atbash')),
            ActionChip(label: const Text('Vigenere+'), onPressed: () => runOp('vigenere_enc')),
            ActionChip(label: const Text('Vigenere-'), onPressed: () => runOp('vigenere_dec')),
            ActionChip(label: const Text('Caesar 1..25'), onPressed: () => runOp('caesar_all')),
            ActionChip(label: const Text('XOR'), onPressed: () => runOp('xor')),
            ActionChip(label: const Text('RC4'), onPressed: () => runOp('rc4')),
            ActionChip(label: const Text('JWT Decode'), onPressed: () => runOp('jwt_decode')),
            ActionChip(label: const Text('JWT Sign'), onPressed: () => runOp('jwt_sign')),
            ActionChip(label: const Text('Hash ID'), onPressed: () => runOp('hash_id')),
            ActionChip(label: const Text('Pass Audit'), onPressed: () => runOp('pass_audit')),
            ActionChip(label: const Text('Gen Secret'), onPressed: () => runOp('gen_secret')),
          ],
        ),
      ],
    );
  }

  Widget _buildForensicsTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          s.t(
            'التحليل الجنائي للملفات التنفيذية (ELF/DEX/APK/PE)، حساب الإنتروبي، التفريغ الست عشري، واستخراج السلاسل النصية.',
            'Binary forensics for ELF/DEX/APK/PE files: architecture decoding, Shannon entropy, hex dump, and string extraction.',
          ),
          style: const TextStyle(fontSize: 12, color: Color(0xFFA1A1AA)),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _inspectLocalFileForensics,
              icon: const Icon(Icons.file_open, size: 16),
              label: Text(s.t('تحليل ملف (Hex / Entropy / Strings)', 'Inspect File Forensics')),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      final res = await FilePicker.platform.pickFiles(type: FileType.any);
                      if (res == null || res.files.single.path == null) return;
                      final apkPath = res.files.single.path!;
                      await _runTask('APK Static Inspection', () async {
                        final info = await ShellService.inspectApkNative(apkPath);
                        return const JsonEncoder.withIndent('  ').convert(info);
                      });
                    },
              icon: const Icon(Icons.android, size: 16),
              label: Text(s.t('التحليل الساكن لحزمة APK', 'Static APK Analysis')),
            ),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _runTask('Kernel & Process Snapshot', () async {
                        final res = await ShellService.exec(
                          command: 'uname -a; getenforce 2>/dev/null; mount | head -n 30; ps -A 2>/dev/null | head -n 45',
                          workingDir: widget.projectDir,
                          config: widget.shellConfig,
                        );
                        return res.combinedOutput;
                      }),
              icon: const Icon(Icons.memory, size: 16),
              label: Text(s.t('لقطة النواة والعمليات', 'Kernel & Processes')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildComplianceTab(S s, IdePalette pal) {
    final checks = [
      (
        'OWASP Top 10 (Web)',
        'Audit target against Broken Access Control, Cryptographic Failures, Injection, SSRF, and Misconfiguration.',
        'Perform an OWASP Top 10 security verification workflow for ${_targetCtrl.text.trim()} using web_security_audit, ssl_audit, and dir_fuzz.'
      ),
      (
        'OWASP MASVS (Android APK)',
        'Inspect exported components, backup/debug flags, hardcoded API keys, and native library hardening.',
        'Audit Android workspace/APKs for OWASP MASVS security compliance.'
      ),
      (
        'Linux Host Hardening (CIS Baseline)',
        'Verify kernel parameters, listening sockets, SUID binaries, file permissions, and firewall rules.',
        'Run a read-only Linux security hardening audit on this environment and summarize remediation steps.'
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: checks.map((c) {
        return HubCard(
          palette: pal,
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(c.$2, style: const TextStyle(fontSize: 11, color: Color(0xFFA1A1AA))),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => widget.onSendToAgent(c.$3),
                child: Text(s.t('تشغيل التدقيق', 'Run Audit'), style: const TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildArsenalTab(S s, IdePalette pal) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _aiMissionCtrl,
                decoration: InputDecoration(
                  hintText: s.t('تكليف الوكيل الذكي بمهمة أمنية مستقلة...', 'Assign autonomous security assessment objective...'),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () {
                final text = _aiMissionCtrl.text.trim();
                if (text.isEmpty) return;
                widget.onSendToAgent(text);
              },
              icon: const Icon(Icons.auto_awesome, size: 15),
              label: Text(s.t('تنفيذ', 'Execute')),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _runTask(
                    s.t('تثبيت حزمة أدوات الأمن السيبراني', 'Provisioning Security Toolkit'),
                    () async {
                      final res = await EnvManagerService.installPackages(
                        packages: CyberArsenalData.installableSecurityPackages,
                        config: widget.shellConfig,
                        projectDir: widget.projectDir,
                      );
                      return res.combinedOutput;
                    },
                  ),
          icon: const Icon(Icons.download_for_offline, size: 16),
          label: Text(s.t('تثبيت الترسانة القياسية (nmap, tcpdump, sqlmap, hydra, radare2)', 'Provision Standard Security Arsenal')),
        ),
        const SizedBox(height: 10),
        Text(
          s.t('قوالب الأوامر التشغيلية المعتمدة:', 'Authorized Command Templates:'),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        ...CyberArsenalData.templates.map((tpl) {
          final resolvedCmd = tpl.command.replaceAll('<TARGET>', _targetCtrl.text.trim().isEmpty ? '127.0.0.1' : _targetCtrl.text.trim());
          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: pal.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pal.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            s.isAr ? tpl.titleAr : tpl.titleEn,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          if (tpl.requiresRoot) ...[
                            const SizedBox(width: 6),
                            StatusPill(label: 'ROOT', color: pal.danger),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          resolvedCmd,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFFA1A1AA)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: s.t('نسخ', 'Copy'),
                  icon: const Icon(Icons.copy, size: 16),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: resolvedCmd));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied: $resolvedCmd')));
                  },
                ),
                IconButton(
                  tooltip: s.t('تشغيل في الطرفية', 'Run in Shell'),
                  icon: Icon(Icons.play_arrow, size: 18, color: pal.accent),
                  onPressed: () => widget.onRunInTerminal(resolvedCmd),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
