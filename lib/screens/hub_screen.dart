import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../services/shell_service.dart';
import '../theme/ide_theme.dart';

class HubModuleItem {
  final int tabIndex;
  final IconData icon;
  final String title;
  final String subtitleAr;
  final String subtitleEn;
  final String badge;

  const HubModuleItem({
    required this.tabIndex,
    required this.icon,
    required this.title,
    required this.subtitleAr,
    required this.subtitleEn,
    required this.badge,
  });
}

class HubScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final String projectDir;
  final ShellConfig shellConfig;
  final ValueChanged<int> onNavigateTab;
  final void Function(String prompt) onSendToAgent;
  final VoidCallback onOpenCommandPalette;

  const HubScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.projectDir,
    required this.shellConfig,
    required this.onNavigateTab,
    required this.onSendToAgent,
    required this.onOpenCommandPalette,
  });

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends State<HubScreen> {
  Map<String, dynamic> _info = {};
  Map<String, dynamic> _stats = {};
  String _search = '';
  final TextEditingController _quickAiCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadTelemetry();
  }

  Future<void> _loadTelemetry() async {
    final info = await ShellService.getDeviceInfo();
    final stats = await ShellService.readSystemStats();
    if (!mounted) return;
    setState(() {
      _info = info;
      _stats = stats;
    });
  }

  String _fmtGb(dynamic bytes) {
    final b = (bytes as num?)?.toDouble() ?? 0;
    if (b <= 0) return '--';
    return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;
    final hasSu = _info['hasSu'] == true;

    final modules = [
      HubModuleItem(
        tabIndex: 1,
        icon: Icons.auto_awesome,
        title: s.tabAgent,
        subtitleAr: 'بيئة تنفيذ مستقلة تتحكم بالنظام وتثبت الحزم وتنجز المهام البرمجية والأمنية',
        subtitleEn: 'Autonomous engineering agent with 33 tools and full container control',
        badge: '33 TOOLS',
      ),
      HubModuleItem(
        tabIndex: 2,
        icon: Icons.code,
        title: s.tabEditor,
        subtitleAr: 'محرر شيفرة متعدد الملفات مع تلوين الصيغ وتشغيل 22+ لغة برمجة',
        subtitleEn: 'Multi-file syntax-highlighted editor & 22+ language execution engine',
        badge: '22+ LANGS',
      ),
      HubModuleItem(
        tabIndex: 3,
        icon: Icons.terminal,
        title: s.tabTerminal,
        subtitleAr: 'طرفية متعددة الجلسات تدعم Root و PRoot و Chroot و Termux و Shizuku',
        subtitleEn: 'Multi-TTY Root/PRoot/Chroot/Termux/Shizuku + streaming background tasks',
        badge: 'MULTI-TTY',
      ),
      HubModuleItem(
        tabIndex: 4,
        icon: Icons.security,
        title: s.tabCyber,
        subtitleAr: 'منظومة الأمن السيبراني: استطلاع الشبكة، الويب و SSL، OSINT، التشفير، التحليل الجنائي',
        subtitleEn: 'Network & Socket recon, Web/SSL, OSINT, Crypto/JWT, Forensics & OWASP',
        badge: 'SUITE',
      ),
      HubModuleItem(
        tabIndex: 5,
        icon: Icons.android,
        title: s.tabAndroid,
        subtitleAr: 'فحص التطبيقات المثبتة، التحليل الساكن لملفات APK، Logcat الحي، وخصائص النظام',
        subtitleEn: 'Package inspector, static APK analyzer, Logcat & OS build telemetry',
        badge: 'ANDROID',
      ),
      HubModuleItem(
        tabIndex: 6,
        icon: Icons.api,
        title: s.tabApiStudio,
        subtitleAr: 'مختبر REST و GraphQL و WebSocket مع تصدير cURL وتوليد الكود',
        subtitleEn: 'Enterprise REST, GraphQL & live WebSocket testing with cURL export',
        badge: 'HTTP/WS',
      ),
      HubModuleItem(
        tabIndex: 7,
        icon: Icons.storage,
        title: s.tabDatabase,
        subtitleAr: 'تنفيذ استعلامات SQLite، تحويل JSON/CSV والنماذج، ومختبر Regex',
        subtitleEn: 'SQLite query runner, JSON/CSV model synthesis & live Regex engine',
        badge: 'SQL/JSON',
      ),
      HubModuleItem(
        tabIndex: 8,
        icon: Icons.merge_type,
        title: s.tabGit,
        subtitleAr: 'إدارة مستودعات Git: Clone و Diff و Commit و Branches مع التوثيق الذكي',
        subtitleEn: 'Complete Git repository client with branch, diff & commit automation',
        badge: 'GIT',
      ),
      HubModuleItem(
        tabIndex: 9,
        icon: Icons.dns_outlined,
        title: s.tabDevOps,
        subtitleAr: 'منسق SSH/SCP ومولدات Docker و Kubernetes و Nginx و Systemd',
        subtitleEn: 'SSH/SCP orchestrator & Dockerfile/Compose/K8s/Nginx generators',
        badge: 'DEVOPS',
      ),
      HubModuleItem(
        tabIndex: 10,
        icon: Icons.calculate_outlined,
        title: s.tabUtilities,
        subtitleAr: 'حاسبة CIDR، قياس RTT، محولات الأنظمة العددية والزمن، UUID، ومقارن النصوص',
        subtitleEn: 'IPv4 CIDR calculator, RTT ping, radix/epoch converters & text diff',
        badge: 'UTILS',
      ),
      HubModuleItem(
        tabIndex: 11,
        icon: Icons.layers_outlined,
        title: s.tabPackages,
        subtitleAr: 'تجهيز توزيعات Alpine/Ubuntu، متجر الحزم، وإدارة الخوادم الخلفية',
        subtitleEn: 'One-click Linux RootFS provisioning, package store & daemon manager',
        badge: 'RUNTIME',
      ),
      HubModuleItem(
        tabIndex: 12,
        icon: Icons.public,
        title: s.tabBrowser,
        subtitleAr: 'متصفح مدمج لمعاينة Localhost ووحدة تحكم JavaScript وفحص المصدر',
        subtitleEn: 'Integrated viewport, localhost bar, JS console & source inspector',
        badge: 'WEBVIEW',
      ),
      HubModuleItem(
        tabIndex: 13,
        icon: Icons.hub_outlined,
        title: s.tabProviders,
        subtitleAr: 'إدارة 13+ مزود نماذج ذكاء اصطناعي وضبط سياسات الصلاحيات والاستقلالية',
        subtitleEn: '13+ AI API providers & autonomous agent governance controls',
        badge: 'MODELS',
      ),
      HubModuleItem(
        tabIndex: 14,
        icon: Icons.menu_book_outlined,
        title: s.tabEncyclopedia,
        subtitleAr: 'موسوعة القوالب والشيفرات القياسية الجاهزة بمختلف لغات البرمجة',
        subtitleEn: 'Standard multi-language reference templates & production boilerplates',
        badge: 'ARCHIVE',
      ),
      HubModuleItem(
        tabIndex: 15,
        icon: Icons.tune,
        title: s.tabSettings,
        subtitleAr: 'تخصيص السمات المؤسسية واللغة وإدارة مجلد العمل والنسخ الاحتياطي ZIP',
        subtitleEn: 'Theme presets, localization, workspace directory & ZIP archiving',
        badge: 'CONFIG',
      ),
    ];

    final filtered = modules.where((m) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return m.title.toLowerCase().contains(q) ||
          m.subtitleAr.toLowerCase().contains(q) ||
          m.subtitleEn.toLowerCase().contains(q);
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: pal.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset('assets/logo_101.jpg', width: 54, height: 44, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '101 HUB IDE',
                          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 1.4, color: pal.accent),
                        ),
                        Text(
                          s.t('منصة التطوير والأمن السيبراني المتكاملة — 101 HUB | Black Demon', 'Enterprise Mobile Engineering & Security Platform — 101 HUB | Black Demon'),
                          style: const TextStyle(fontSize: 11, color: Color(0xFFA1A1AA)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: s.commandPalette,
                    icon: const Icon(Icons.bolt, size: 20),
                    onPressed: widget.onOpenCommandPalette,
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 20),
                    onPressed: _loadTelemetry,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusPill(
                    label: hasSu ? 'ROOT (${_info['rootManager']})' : 'NON-ROOT COMPATIBLE',
                    color: pal.accent,
                    icon: hasSu ? Icons.verified_user : Icons.phone_android,
                  ),
                  StatusPill(label: 'MODE: ${widget.shellConfig.modeDisplayName.toUpperCase()}', color: pal.secondaryAccent),
                  StatusPill(label: 'ABI: ${_info['abi'] ?? '...'}', color: pal.info),
                  StatusPill(label: 'RAM: ${_fmtGb(_stats['availRamBytes'])} / ${_fmtGb(_stats['totalRamBytes'])}', color: pal.info),
                  StatusPill(label: 'DISK: ${_fmtGb(_stats['availStorageBytes'])}', color: pal.info),
                  if ((_stats['batteryPct'] as num? ?? -1) >= 0)
                    StatusPill(label: 'BAT: ${_stats['batteryPct']}%', color: pal.info),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        HubCard(
          palette: pal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.terminal, color: pal.accent, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _quickAiCtrl,
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) {
                      widget.onSendToAgent(v.trim());
                      _quickAiCtrl.clear();
                    }
                  },
                  decoration: InputDecoration(
                    hintText: s.t('أدخل مهمة تنفيذية للوكيل الذكي...', 'Dispatch directive to Autonomous Agent...'),
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
              FilledButton(
                onPressed: () {
                  final v = _quickAiCtrl.text.trim();
                  if (v.isEmpty) {
                    widget.onNavigateTab(1);
                    return;
                  }
                  widget.onSendToAgent(v);
                  _quickAiCtrl.clear();
                },
                child: Text(s.t('تنفيذ', 'Execute')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          decoration: InputDecoration(
            hintText: s.t('تصفية الوحدات والأقسام الهندسية...', 'Filter engineering modules...'),
            prefixIcon: const Icon(Icons.search, size: 18),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _search = v),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.32,
          ),
          itemCount: filtered.length,
          itemBuilder: (_, idx) {
            final m = filtered[idx];
            return HubCard(
              palette: pal,
              onTap: () => widget.onNavigateTab(m.tabIndex),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: pal.surfaceAlt,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: pal.border),
                        ),
                        child: Icon(m.icon, size: 18, color: pal.accent),
                      ),
                      const Spacer(),
                      StatusPill(label: m.badge, color: pal.secondaryAccent),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    m.title,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.isAr ? m.subtitleAr : m.subtitleEn,
                    style: const TextStyle(fontSize: 10.8, color: Color(0xFF9E9EA8)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            s.copyright,
            style: const TextStyle(fontSize: 11, color: Color(0xFF71717A), fontFamily: 'monospace'),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
