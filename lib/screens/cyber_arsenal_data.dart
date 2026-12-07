class CyberCommandTemplate {
  final String category;
  final String titleAr;
  final String titleEn;
  final String command;
  final bool requiresRoot;

  const CyberCommandTemplate({
    required this.category,
    required this.titleAr,
    required this.titleEn,
    required this.command,
    this.requiresRoot = false,
  });
}

class CyberArsenalData {
  static const List<String> installableSecurityPackages = [
    'nmap',
    'tcpdump',
    'sqlmap',
    'hydra',
    'netcat-openbsd',
    'socat',
    'whois',
    'bind-tools',
    'openssl',
    'curl',
    'wget',
    'python3',
    'git',
    'radare2',
    'binutils',
    'strace',
  ];

  static const List<CyberCommandTemplate> templates = [
    CyberCommandTemplate(
      category: 'Nmap Recon',
      titleAr: 'فحص سريع لأهم 1000 منفذ والخدمات',
      titleEn: 'Nmap Fast Service & Version Scan',
      command: 'nmap -sV -T4 --top-ports 1000 <TARGET>',
    ),
    CyberCommandTemplate(
      category: 'Nmap Recon',
      titleAr: 'فحص عميق بالسكربتات واكتشاف النظام (Root)',
      titleEn: 'Nmap OS + Default Scripts (Root SYN)',
      command: 'nmap -sS -sV -sC -O <TARGET>',
      requiresRoot: true,
    ),
    CyberCommandTemplate(
      category: 'Nmap Recon',
      titleAr: 'كشف ثغرات NSE الشامل',
      titleEn: 'Nmap Vuln NSE Scripts',
      command: 'nmap -sV --script=vuln <TARGET>',
    ),
    CyberCommandTemplate(
      category: 'Nmap Recon',
      titleAr: 'مسح أجهزة الشبكة المحلية (Ping Sweep)',
      titleEn: 'Nmap LAN Host Discovery',
      command: 'nmap -sn 192.168.1.0/24',
    ),
    CyberCommandTemplate(
      category: 'Packet Capture',
      titleAr: 'التقاط 50 حزمة شبكة وتحليلها (Root)',
      titleEn: 'Tcpdump Capture 50 Packets (Root)',
      command: 'tcpdump -i any -c 50 -nn -v',
      requiresRoot: true,
    ),
    CyberCommandTemplate(
      category: 'Packet Capture',
      titleAr: 'مراقبة حزم HTTP/DNS فقط (Root)',
      titleEn: 'Tcpdump HTTP & DNS Sniff (Root)',
      command: 'tcpdump -i any -c 40 -A "port 53 or port 80"',
      requiresRoot: true,
    ),
    CyberCommandTemplate(
      category: 'Android Network',
      titleAr: 'عرض جميع الاتصالات والمنافذ المفتوحة بالجهاز',
      titleEn: 'Inspect Active Sockets & PIDs',
      command: 'ss -tunap 2>/dev/null || netstat -tunap 2>/dev/null || cat /proc/net/tcp',
    ),
    CyberCommandTemplate(
      category: 'Android Network',
      titleAr: 'فحص جدار الحماية IPTables (Root)',
      titleEn: 'Inspect Kernel IPTables Rules (Root)',
      command: 'iptables -L -n -v && iptables -t nat -L -n -v',
      requiresRoot: true,
    ),
    CyberCommandTemplate(
      category: 'Android Network',
      titleAr: 'تفاصيل الواي فاي وحالة الشبكة (Root/Shell)',
      titleEn: 'Dump Wi-Fi State & Neighbors',
      command: 'dumpsys wifi | grep -E "SSID|BSSID|RSSI|LinkSpeed|IP" | head -n 40',
      requiresRoot: true,
    ),
    CyberCommandTemplate(
      category: 'Web & TLS',
      titleAr: 'فحص شهادة SSL وبروتوكولات TLS',
      titleEn: 'OpenSSL TLS Handshake & Cert Chain',
      command: 'echo | openssl s_client -connect <TARGET>:443 -servername <TARGET> 2>/dev/null | openssl x509 -noout -text | head -n 40',
    ),
    CyberCommandTemplate(
      category: 'Web & TLS',
      titleAr: 'اختبار ترويسات HTTP والتوجيهات',
      titleEn: 'Curl Verbose Response & Headers',
      command: 'curl -ILks -m 15 https://<TARGET>',
    ),
    CyberCommandTemplate(
      category: 'Android Forensics',
      titleAr: 'فحص حالة SELinux وخصائص النظام الأمنية',
      titleEn: 'Check SELinux, Verified Boot & Build Props',
      command: 'getenforce 2>/dev/null; getprop ro.boot.verifiedbootstate; getprop ro.build.version.security_patch; getprop ro.debuggable',
    ),
    CyberCommandTemplate(
      category: 'Android Forensics',
      titleAr: 'عرض وحدات Magisk / KernelSU المثبتة (Root)',
      titleEn: 'List Root Modules (Magisk/KSU)',
      command: 'ls -la /data/adb/modules 2>/dev/null || ls -la /data/adb/ksu/modules 2>/dev/null',
      requiresRoot: true,
    ),
    CyberCommandTemplate(
      category: 'Android Forensics',
      titleAr: 'فحص قواعد بيانات التطبيقات المحفوظة (Root)',
      titleEn: 'List App Data Directories (Root)',
      command: 'ls -la /data/data/ | head -n 60',
      requiresRoot: true,
    ),
    CyberCommandTemplate(
      category: 'Utilities',
      titleAr: 'فحص سريع بـ Netcat لاتصال منفذ',
      titleEn: 'Netcat TCP Banner Probe',
      command: 'nc -vz -w 3 <TARGET> 80',
    ),
    CyberCommandTemplate(
      category: 'Utilities',
      titleAr: 'تشغيل خادم HTTP محلي لمشاركة الملفات',
      titleEn: 'Python Quick HTTP Server on 8080',
      command: 'python3 -m http.server 8080',
    ),
  ];
}
