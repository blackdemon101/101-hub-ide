enum AppLang { ar, en }

class S {
  final AppLang lang;
  const S(this.lang);

  bool get isAr => lang == AppLang.ar;

  String t(String ar, String en) => isAr ? ar : en;

  String get appName => '101 HUB IDE';
  String get developer => 'Black Demon';
  String get org => '101 HUB';
  String get copyright => '© 2026 101 HUB — Developed by Black Demon';

  // Navigation Modules (16 Enterprise Workbenches)
  String get tabHub => t('مركز القيادة', 'Command Hub');
  String get tabAgent => t('الوكيل الذكي', 'Autonomous Agent');
  String get tabEditor => t('محرر الشيفرة', 'Code Editor');
  String get tabTerminal => t('الطرفية الشاملة', 'Universal Shell');
  String get tabCyber => t('منظومة الأمن السيبراني', 'Cybersecurity Suite');
  String get tabAndroid => t('تحليل نظام أندرويد', 'Android Internals');
  String get tabApiStudio => t('مختبر الواجهات البرمجية', 'API & WebSocket Studio');
  String get tabDatabase => t('إدارة البيانات وقواعد البيانات', 'Data & SQL Studio');
  String get tabGit => t('إدارة الإصدارات', 'Version Control (Git)');
  String get tabDevOps => t('الحاويات والبنية السحابية', 'DevOps & Infrastructure');
  String get tabUtilities => t('الأدوات الهندسية المساعدة', 'Engineering Utilities');
  String get tabPackages => t('إدارة البيئات والحزم', 'Environments & Packages');
  String get tabBrowser => t('المتصفح والفحص التقني', 'Web Inspector');
  String get tabProviders => t('مزودو النماذج الذكية', 'Model Providers');
  String get tabEncyclopedia => t('الموسوعة الهندسية', 'Code Encyclopedia');
  String get tabSettings => t('الإعدادات والمظهر', 'System Settings');

  String get agentSubtitle => t(
        'بيئة تنفيذ مستقلة متكاملة الصلاحيات: تطوير البرمجيات، تثبيت الحزم والأدوات تلقائيًا، إدارة أنظمة Root و PRoot و Chroot و Termux و Shizuku، وإجراء الفحوصات الأمنية والشبكية.',
        'Autonomous full-control engineering environment: software synthesis, automated toolchain provisioning, Root/PRoot/Chroot/Termux/Shizuku orchestration, and authorized security diagnostics.',
      );
  String get chooseProvider => t('تحديد مزود الخدمة', 'Select Model Provider');
  String get clearChat => t('إفراغ السجل', 'Clear Session');
  String get agentWorking => t('قيد المعالجة والتنفيذ...', 'Executing autonomous workflow...');
  String get agentHint => t(
        'أدخل المهمة الهندسية، أمر التثبيت، أو طلب الفحص الأمني...',
        'Specify engineering objective, provisioning task, or security assessment...',
      );
  String get needApiKey => t(
        'يرجى إعداد مفتاح API صالح أو تحديد مزود نشط في قسم مزودي النماذج أولًا.',
        'Configure a valid API key or select an active provider in Model Providers before execution.',
      );

  String get emptyFolder => t('الدليل فارغ', 'Directory is empty');
  String get selectFileHint => t(
        'حدد ملفًا للتحرير والتنفيذ أو أنشئ ملفًا من القوالب المعتمدة',
        'Select a file to inspect and execute, or initialize a new source file',
      );
  String get changeProjectFolder => t('تحديد مسار المشروع', 'Select Workspace Directory');
  String get newFile => t('ملف جديد', 'New File');
  String get newFolder => t('مجلد جديد', 'New Directory');
  String get cancel => t('إلغاء', 'Cancel');
  String get create => t('إنشاء', 'Create');
  String get delete => t('حذف', 'Delete');
  String get save => t('حفظ', 'Save');
  String get run => t('تنفيذ', 'Execute');
  String get snippets => t('القوالب القياسية', 'Standard Templates');
  String get search => t('بحث', 'Find');
  String get replace => t('استبدال', 'Replace');

  String get terminalSetup => t('إعداد بيئات التشغيل', 'Runtime Environment Configuration');
  String get modeLabel => t('وضع التنفيذ', 'Execution Mode');
  String get clearScreen => t('مسح المخرجات', 'Clear Console');
  String get copyOutput => t('نسخ السجل', 'Copy Output');

  String get cyberTitle => t('منظومة الأمن السيبراني والاستطلاع', 'Enterprise Cybersecurity & Intelligence Suite');
  String get discoverLan => t('استكشاف الشبكة المحلية', 'LAN Discovery');
  String get scanPorts => t('فحص المنافذ والخدمات', 'Port & Service Audit');
  String get reconSslHttp => t('فحص SSL وترويسات HTTP', 'SSL & HTTP Security Audit');
  String get analyzeWithAgent => t('إحالة للتحليل الذكي', 'Analyze via Agent');

  String get browserTab => t('العرض المباشر', 'Viewport');
  String get inspectorTab => t('الفحص البرمجي', 'Source Inspector');

  String get addProvider => t('إضافة مزود جديد', 'Register Provider');
  String get testConnection => t('التحقق من الاتصال', 'Verify Connectivity');
  String get close => t('إغلاق', 'Close');
  String get allSections => t('دليل الوحدات والأقسام', 'Workspace Modules');
  String get commandPalette => t('لوحة الأوامر السريعة', 'Command Palette');
}
