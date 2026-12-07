import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../models/shell_config.dart';
import '../theme/ide_theme.dart';

class SettingsScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;
  final ValueChanged<IdeThemePreset> onThemeChanged;
  final VoidCallback onToggleLang;
  final String projectDir;
  final ValueChanged<String> onProjectDirChanged;
  final ShellConfig shellConfig;
  final ValueChanged<ShellConfig> onShellConfigChanged;

  const SettingsScreen({
    super.key,
    required this.s,
    required this.palette,
    required this.onThemeChanged,
    required this.onToggleLang,
    required this.projectDir,
    required this.onProjectDirChanged,
    required this.shellConfig,
    required this.onShellConfigChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _promptCtrl = TextEditingController();
  String _backupStatus = '';

  @override
  void initState() {
    super.initState();
    _promptCtrl.text = widget.shellConfig.customSystemPrompt;
  }

  Future<void> _exportWorkspaceZip() async {
    try {
      final zipPath = '${widget.projectDir}_backup_${DateTime.now().millisecondsSinceEpoch}.zip';
      final encoder = ZipFileEncoder();
      encoder.create(zipPath);
      await encoder.addDirectory(Directory(widget.projectDir));
      encoder.close();
      if (mounted) setState(() => _backupStatus = 'Exported backup ZIP to:\n$zipPath');
    } catch (e) {
      if (mounted) setState(() => _backupStatus = 'Backup error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SectionBanner(
          title: s.tabSettings,
          subtitle: s.t('تخصيص المظهر الاحترافي واللغة ومجلد المشاريع وتوجيهات الوكيل', 'Customize IDE Theme, Language, Workspace & Agent Behavior'),
          icon: Icons.palette_outlined,
          palette: pal,
        ),
        const SizedBox(height: 12),
        HubCard(
          palette: pal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('سمات التصميم الاحترافية', 'IDE Visual Themes'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: IdeThemePreset.values.map((preset) {
                  final pPal = IdePalette.fromPreset(preset);
                  final selected = pal.preset == preset;
                  return ChoiceChip(
                    selected: selected,
                    avatar: CircleAvatar(backgroundColor: pPal.accent, radius: 7),
                    label: Text(s.isAr ? pPal.nameAr : pPal.nameEn, style: const TextStyle(fontSize: 12)),
                    onSelected: (_) => widget.onThemeChanged(preset),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.translate),
                title: Text(s.t('اللغة / Language', 'Language / اللغة')),
                subtitle: Text(s.isAr ? 'العربية' : 'English'),
                trailing: OutlinedButton(
                  onPressed: widget.onToggleLang,
                  child: Text(s.isAr ? 'Switch to EN' : 'التبديل للعربية'),
                ),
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
              Text(s.t('مساحة العمل والنسخ الاحتياطي', 'Workspace & Backup'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(widget.projectDir, style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: Colors.white70)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final dir = await FilePicker.platform.getDirectoryPath();
                      if (dir != null && dir.isNotEmpty) {
                        widget.onProjectDirChanged(dir);
                      }
                    },
                    icon: const Icon(Icons.folder_open, size: 17),
                    label: Text(s.changeProjectFolder),
                  ),
                  FilledButton.icon(
                    onPressed: _exportWorkspaceZip,
                    icon: const Icon(Icons.archive_outlined, size: 17),
                    label: Text(s.t('تصدير المشروع ZIP', 'Export Workspace ZIP')),
                  ),
                ],
              ),
              if (_backupStatus.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SelectableText(_backupStatus, style: TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: pal.success)),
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
              Text(s.t('تعليمات مخصصة إضافية للوكيل الذكي', 'Custom System Instructions for AI Agent'), style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              TextField(
                controller: _promptCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: s.t('مثال: اكتب دائمًا اختبارات وحدات واستخدم تعليقات واضحة...', 'e.g. Always include unit tests and type hints...'),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () {
                  widget.onShellConfigChanged(
                    widget.shellConfig.copyWith(customSystemPrompt: _promptCtrl.text.trim()),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(s.t('تم حفظ إعدادات الوكيل', 'Saved agent instructions'))),
                  );
                },
                child: Text(s.save),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
