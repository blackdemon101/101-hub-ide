import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/app_strings.dart';
import 'models/ai_provider.dart';
import 'models/shell_config.dart';
import 'screens/agent_screen.dart';
import 'screens/android_screen.dart';
import 'screens/api_studio_screen.dart';
import 'screens/browser_screen.dart';
import 'screens/cyber_screen.dart';
import 'screens/database_screen.dart';
import 'screens/devops_screen.dart';
import 'screens/editor_screen.dart';
import 'screens/encyclopedia_screen.dart';
import 'screens/git_screen.dart';
import 'screens/hub_screen.dart';
import 'screens/packages_screen.dart';
import 'screens/providers_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/terminal_screen.dart';
import 'screens/utilities_screen.dart';
import 'theme/ide_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Hub101App());
}

class Hub101App extends StatefulWidget {
  const Hub101App({super.key});

  @override
  State<Hub101App> createState() => _Hub101AppState();
}

class _Hub101AppState extends State<Hub101App> {
  AppLang _lang = AppLang.ar;
  IdeThemePreset _themePreset = IdeThemePreset.obsidian101;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLang = prefs.getString('app_lang');
    final savedTheme = prefs.getString('theme_preset');
    if (!mounted) return;
    setState(() {
      if (savedLang == 'en') _lang = AppLang.en;
      if (savedTheme != null) {
        _themePreset = IdeThemePreset.values.firstWhere(
          (e) => e.name == savedTheme,
          orElse: () => IdeThemePreset.obsidian101,
        );
      }
    });
  }

  Future<void> _toggleLang() async {
    final next = _lang == AppLang.ar ? AppLang.en : AppLang.ar;
    setState(() => _lang = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_lang', next.name);
  }

  Future<void> _changeTheme(IdeThemePreset preset) async {
    setState(() => _themePreset = preset);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_preset', preset.name);
  }

  @override
  Widget build(BuildContext context) {
    final palette = IdePalette.fromPreset(_themePreset);
    return MaterialApp(
      title: '101 HUB IDE',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: palette.toThemeData(),
      builder: (context, child) => Directionality(
        textDirection: _lang == AppLang.ar ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      home: IdeHomePage(
        lang: _lang,
        palette: palette,
        onToggleLang: _toggleLang,
        onThemeChanged: _changeTheme,
      ),
    );
  }
}

class IdeHomePage extends StatefulWidget {
  final AppLang lang;
  final IdePalette palette;
  final VoidCallback onToggleLang;
  final ValueChanged<IdeThemePreset> onThemeChanged;

  const IdeHomePage({
    super.key,
    required this.lang,
    required this.palette,
    required this.onToggleLang,
    required this.onThemeChanged,
  });

  @override
  State<IdeHomePage> createState() => _IdeHomePageState();
}

class _IdeHomePageState extends State<IdeHomePage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _tabIndex = 0;
  List<AIProvider> _providers = [];
  String? _activeProviderId;
  String _projectDir = '';
  ShellConfig _shellConfig = const ShellConfig();
  int _refreshToken = 0;
  String? _pendingAgentPrompt;
  String? _pendingHtmlPreview;
  String? _pendingTerminalCommand;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initWorkspace();
  }

  Future<void> _initWorkspace() async {
    final prefs = await SharedPreferences.getInstance();

    final rawProviders = prefs.getString('ai_providers');
    if (rawProviders != null && rawProviders.isNotEmpty) {
      final saved = AIProvider.decodeList(rawProviders);
      final existingIds = saved.map((e) => e.id).toSet();
      final merged = [...saved];
      for (final preset in AIProvider.presets()) {
        if (!existingIds.contains(preset.id)) {
          merged.add(preset);
        }
      }
      _providers = merged;
    } else {
      _providers = AIProvider.presets();
      await prefs.setString('ai_providers', AIProvider.encodeList(_providers));
    }
    _activeProviderId = prefs.getString('active_provider_id') ?? _providers.first.id;

    final savedDir = prefs.getString('project_dir');
    if (savedDir != null && savedDir.isNotEmpty) {
      _projectDir = savedDir;
    } else {
      final appDir = await getApplicationDocumentsDirectory();
      _projectDir = p.join(appDir.path, 'projects', '101_workspace');
    }
    await Directory(_projectDir).create(recursive: true);

    final rawShell = prefs.getString('shell_config');
    if (rawShell != null && rawShell.isNotEmpty) {
      _shellConfig = ShellConfig.fromJson(jsonDecode(rawShell) as Map<String, dynamic>);
    }

    if (mounted) setState(() => _initialized = true);
  }

  AIProvider? get _activeProvider {
    if (_providers.isEmpty) return null;
    return _providers.firstWhere(
      (e) => e.id == _activeProviderId,
      orElse: () => _providers.first,
    );
  }

  Future<void> _saveProviders(List<AIProvider> list) async {
    setState(() => _providers = list);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ai_providers', AIProvider.encodeList(list));
  }

  Future<void> _selectProvider(AIProvider p) async {
    setState(() => _activeProviderId = p.id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_provider_id', p.id);
  }

  Future<void> _changeProjectDir(String dir) async {
    await Directory(dir).create(recursive: true);
    setState(() {
      _projectDir = dir;
      _refreshToken++;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('project_dir', dir);
  }

  Future<void> _saveShellConfig(ShellConfig cfg) async {
    setState(() => _shellConfig = cfg);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shell_config', jsonEncode(cfg.toJson()));
  }

  void _sendPromptToAgent(String prompt) {
    setState(() {
      _pendingAgentPrompt = prompt;
      _tabIndex = 1;
    });
  }

  void _openHtmlPreview(String html, String title) {
    setState(() {
      _pendingHtmlPreview = html;
      _tabIndex = 12;
    });
  }

  void _runInTerminal(String command) {
    setState(() {
      _pendingTerminalCommand = command;
      _tabIndex = 3;
    });
  }

  void _openCommandPalette(S s) {
    final pal = widget.palette;
    final queryCtrl = TextEditingController();
    final commands = <(String label, String category, VoidCallback action)>[
      (s.tabHub, 'Module', () => setState(() => _tabIndex = 0)),
      (s.tabAgent, 'Module', () => setState(() => _tabIndex = 1)),
      (s.tabEditor, 'Module', () => setState(() => _tabIndex = 2)),
      (s.tabTerminal, 'Module', () => setState(() => _tabIndex = 3)),
      (s.tabCyber, 'Module', () => setState(() => _tabIndex = 4)),
      (s.tabAndroid, 'Module', () => setState(() => _tabIndex = 5)),
      (s.tabApiStudio, 'Module', () => setState(() => _tabIndex = 6)),
      (s.tabDatabase, 'Module', () => setState(() => _tabIndex = 7)),
      (s.tabGit, 'Module', () => setState(() => _tabIndex = 8)),
      (s.tabDevOps, 'Module', () => setState(() => _tabIndex = 9)),
      (s.tabUtilities, 'Module', () => setState(() => _tabIndex = 10)),
      (s.tabPackages, 'Module', () => setState(() => _tabIndex = 11)),
      (s.tabBrowser, 'Module', () => setState(() => _tabIndex = 12)),
      (s.tabProviders, 'Module', () => setState(() => _tabIndex = 13)),
      (s.tabEncyclopedia, 'Module', () => setState(() => _tabIndex = 14)),
      (s.tabSettings, 'Module', () => setState(() => _tabIndex = 15)),
      (
        s.t('فحص بيئة الجهاز والأدوات بالوكيل', 'Audit Device & Environment via Agent'),
        'Action',
        () => _sendPromptToAgent(s.t('افحص بيئة الجهاز والأدوات المثبتة وصلاحيات Root', 'Inspect device environment, installed tools, and Root capabilities'))
      ),
      (
        s.t('تثبيت بيئة Alpine PRoot تلقائيًا', 'Auto-Provision Alpine Linux PRoot'),
        'Action',
        () => _sendPromptToAgent(s.t('ثبت بيئة Alpine Linux عبر PRoot وجهز Python و Git', 'Bootstrap Alpine Linux PRoot and install Python and Git'))
      ),
      (
        s.t('مسح منافذ الشبكة المحلية', 'Execute LAN Discovery & ARP Audit'),
        'Action',
        () => setState(() => _tabIndex = 4)
      ),
      (
        s.t('تبديل اللغة (العربية / English)', 'Switch Interface Language'),
        'System',
        widget.onToggleLang
      ),
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          final q = queryCtrl.text.trim().toLowerCase();
          final matches = commands.where((c) => q.isEmpty || c.$1.toLowerCase().contains(q) || c.$2.toLowerCase().contains(q)).toList();
          return AlertDialog(
            backgroundColor: pal.surface,
            title: Text(s.commandPalette, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: double.maxFinite,
              height: 360,
              child: Column(
                children: [
                  TextField(
                    controller: queryCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: s.t('ابحث عن وحدة أو إجراء...', 'Type module or command name...'),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      isDense: true,
                    ),
                    onChanged: (_) => setDlg(() {}),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (_, i) {
                        final item = matches[i];
                        return ListTile(
                          dense: true,
                          title: Text(item.$1, style: const TextStyle(fontSize: 13)),
                          trailing: StatusPill(label: item.$2.toUpperCase(), color: pal.info),
                          onTap: () {
                            Navigator.pop(ctx);
                            item.$3();
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.close)),
            ],
          );
        },
      ),
    );
  }

  void _showAboutDialog(S s) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: widget.palette.surface,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset('assets/logo_101.jpg', width: 100, height: 80, fit: BoxFit.cover),
            ),
            const SizedBox(height: 12),
            const Text('101 HUB IDE', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
            const SizedBox(height: 4),
            const Text('101 HUB | Developed by Black Demon', style: TextStyle(color: Color(0xFFA1A1AA), fontSize: 12)),
            const SizedBox(height: 10),
            Text(
              s.t(
                'منصة هندسية متكاملة لنظام أندرويد: وكيل ذكاء اصطناعي مستقل (33 أداة)، دعم شامل للأجهزة المروتة وغير المروتة (Root/Chroot/PRoot/Termux/Shizuku)، محرر وتشغيل 22+ لغة، منظومة أمن سيبراني متقدمة، تحليل أندرويد و APK، مختبر API/WebSocket/SQLite/Git/DevOps/Utilities.',
                'Enterprise mobile IDE and security platform for Android: autonomous 33-tool engineering agent, full Root & Non-Root orchestration, 22+ language code runner, comprehensive cybersecurity suite, Android/APK internals, and API/WebSocket/SQLite/Git/DevOps/Utilities studios.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFFD4D4D8)),
            ),
            const SizedBox(height: 10),
            Text(s.copyright, style: const TextStyle(fontSize: 10.5, color: Color(0xFF71717A), fontFamily: 'monospace')),
          ],
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(s.close)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = widget.palette;
    if (!_initialized) {
      return Scaffold(body: Center(child: CircularProgressIndicator(color: pal.accent)));
    }
    final s = S(widget.lang);

    final screens = [
      HubScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onNavigateTab: (i) => setState(() => _tabIndex = i),
        onSendToAgent: _sendPromptToAgent,
        onOpenCommandPalette: () => _openCommandPalette(s),
      ),
      AgentScreen(
        s: s,
        palette: pal,
        providers: _providers,
        activeProvider: _activeProvider,
        onSelectProvider: _selectProvider,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onShellConfigChanged: _saveShellConfig,
        onFilesChanged: () => setState(() => _refreshToken++),
        pendingPrompt: _pendingAgentPrompt,
        onClearPendingPrompt: () => setState(() => _pendingAgentPrompt = null),
      ),
      EditorScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onProjectDirChanged: _changeProjectDir,
        onSendToAgent: _sendPromptToAgent,
        onOpenHtmlPreview: _openHtmlPreview,
        refreshToken: _refreshToken,
      ),
      TerminalScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onShellConfigChanged: _saveShellConfig,
        onFilesChanged: () => setState(() => _refreshToken++),
        onSendToAgent: _sendPromptToAgent,
        pendingCommand: _pendingTerminalCommand,
        onClearPendingCommand: () => setState(() => _pendingTerminalCommand = null),
      ),
      CyberScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onSendToAgent: _sendPromptToAgent,
        onRunInTerminal: _runInTerminal,
      ),
      AndroidScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onSendToAgent: _sendPromptToAgent,
      ),
      ApiStudioScreen(
        s: s,
        palette: pal,
        onSendToAgent: _sendPromptToAgent,
      ),
      DatabaseScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onSendToAgent: _sendPromptToAgent,
      ),
      GitScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onFilesChanged: () => setState(() => _refreshToken++),
        onSendToAgent: _sendPromptToAgent,
      ),
      DevOpsScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onFilesChanged: () => setState(() => _refreshToken++),
        onRunInTerminal: _runInTerminal,
        onSendToAgent: _sendPromptToAgent,
      ),
      UtilitiesScreen(
        s: s,
        palette: pal,
      ),
      PackagesScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        shellConfig: _shellConfig,
        onShellConfigChanged: _saveShellConfig,
        onSendToAgent: _sendPromptToAgent,
      ),
      BrowserScreen(
        s: s,
        palette: pal,
        onSendToAgent: _sendPromptToAgent,
        pendingHtml: _pendingHtmlPreview,
        onClearPendingHtml: () => setState(() => _pendingHtmlPreview = null),
      ),
      ProvidersScreen(
        s: s,
        palette: pal,
        providers: _providers,
        activeProviderId: _activeProviderId,
        shellConfig: _shellConfig,
        onShellConfigChanged: _saveShellConfig,
        onProvidersChanged: _saveProviders,
        onSelectProvider: _selectProvider,
      ),
      EncyclopediaScreen(
        s: s,
        palette: pal,
        projectDir: _projectDir,
        onFilesChanged: () => setState(() => _refreshToken++),
        onRunInTerminal: _runInTerminal,
        onSendToAgent: _sendPromptToAgent,
      ),
      SettingsScreen(
        s: s,
        palette: pal,
        onThemeChanged: widget.onThemeChanged,
        onToggleLang: widget.onToggleLang,
        projectDir: _projectDir,
        onProjectDirChanged: _changeProjectDir,
        shellConfig: _shellConfig,
        onShellConfigChanged: _saveShellConfig,
      ),
    ];

    final navLabels = [
      (Icons.dashboard_outlined, s.tabHub),
      (Icons.auto_awesome, s.tabAgent),
      (Icons.code, s.tabEditor),
      (Icons.terminal, s.tabTerminal),
      (Icons.security, s.tabCyber),
      (Icons.android, s.tabAndroid),
      (Icons.api, s.tabApiStudio),
      (Icons.storage, s.tabDatabase),
      (Icons.merge_type, s.tabGit),
      (Icons.dns_outlined, s.tabDevOps),
      (Icons.calculate_outlined, s.tabUtilities),
      (Icons.layers_outlined, s.tabPackages),
      (Icons.public, s.tabBrowser),
      (Icons.hub_outlined, s.tabProviders),
      (Icons.menu_book_outlined, s.tabEncyclopedia),
      (Icons.tune, s.tabSettings),
    ];

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        shape: Border(bottom: BorderSide(color: pal.border)),
        leading: IconButton(
          tooltip: s.allSections,
          icon: const Icon(Icons.menu),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset('assets/logo_101.jpg', width: 30, height: 24, fit: BoxFit.cover),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('101 HUB IDE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, letterSpacing: 0.8, color: pal.accent)),
                const Text('101 HUB | Black Demon', style: TextStyle(fontSize: 9.5, color: Color(0xFF71717A))),
              ],
            ),
            const Spacer(),
            IconButton(
              tooltip: s.commandPalette,
              icon: const Icon(Icons.search, size: 19),
              onPressed: () => _openCommandPalette(s),
            ),
            InkWell(
              onTap: () => setState(() => _tabIndex = 11),
              child: StatusPill(
                label: _shellConfig.modeDisplayName.toUpperCase(),
                color: _shellConfig.isRootMode ? pal.danger : pal.accent,
              ),
            ),
            TextButton(
              onPressed: widget.onToggleLang,
              child: Text(
                widget.lang == AppLang.ar ? 'EN' : 'AR',
                style: TextStyle(color: pal.accent, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.info_outline, size: 18),
              onPressed: () => _showAboutDialog(s),
            ),
          ],
        ),
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: pal.card,
                  border: Border(bottom: BorderSide(color: pal.border)),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset('assets/logo_101.jpg', width: 42, height: 34, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('101 HUB IDE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 0.8, color: pal.accent)),
                        Text(s.allSections, style: const TextStyle(fontSize: 11, color: Color(0xFFA1A1AA))),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: navLabels.length,
                  itemBuilder: (_, idx) {
                    final item = navLabels[idx];
                    final selected = idx == _tabIndex;
                    return ListTile(
                      dense: true,
                      selected: selected,
                      selectedTileColor: Colors.white.withAlpha(18),
                      leading: Icon(item.$1, color: selected ? pal.accent : const Color(0xFF71717A), size: 19),
                      title: Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
                          color: selected ? pal.accent : const Color(0xFFD4D4D8),
                        ),
                      ),
                      onTap: () {
                        setState(() => _tabIndex = idx);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: pal.border))),
                child: Text(
                  s.copyright,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF71717A), fontFamily: 'monospace'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: IndexedStack(index: _tabIndex, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex <= 4 ? _tabIndex : 0,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined), label: s.tabHub),
          NavigationDestination(icon: const Icon(Icons.auto_awesome), label: s.tabAgent),
          NavigationDestination(icon: const Icon(Icons.code), label: s.tabEditor),
          NavigationDestination(icon: const Icon(Icons.terminal), label: s.tabTerminal),
          NavigationDestination(icon: const Icon(Icons.security), label: s.tabCyber),
        ],
      ),
    );
  }
}
