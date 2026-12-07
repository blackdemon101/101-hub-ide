import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/shell_config.dart';
import 'shell_service.dart';

class DistroProfile {
  final String id;
  final String name;
  final String descriptionAr;
  final String descriptionEn;
  final String pkgManager;
  final Map<String, String> rootfsUrlsByArch;

  const DistroProfile({
    required this.id,
    required this.name,
    required this.descriptionAr,
    required this.descriptionEn,
    required this.pkgManager,
    required this.rootfsUrlsByArch,
  });
}

class EnvManagerService {
  static String normalizeArch(String androidAbi) {
    final lower = androidAbi.toLowerCase();
    if (lower.contains('arm64') || lower.contains('aarch64')) return 'aarch64';
    if (lower.contains('armeabi') || lower.contains('arm')) return 'armv7';
    if (lower.contains('x86_64')) return 'x86_64';
    if (lower.contains('x86')) return 'x86';
    return 'aarch64';
  }

  static const List<DistroProfile> distros = [
    DistroProfile(
      id: 'alpine',
      name: 'Alpine Linux 3.20 (Fast & Light ~3MB)',
      descriptionAr: 'توزيعة خفيفة وفائقة السرعة تدعم apk + Python + Node + GCC + أدوات الشبكات.',
      descriptionEn: 'Ultra-lightweight container (~3MB) with apk, Python, Node, GCC, and security tools.',
      pkgManager: 'apk',
      rootfsUrlsByArch: {
        'aarch64': 'https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/aarch64/alpine-minirootfs-3.20.3-aarch64.tar.gz',
        'armv7': 'https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/armv7/alpine-minirootfs-3.20.3-armv7.tar.gz',
        'x86_64': 'https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/x86_64/alpine-minirootfs-3.20.3-x86_64.tar.gz',
        'x86': 'https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/x86/alpine-minirootfs-3.20.3-x86.tar.gz',
      },
    ),
    DistroProfile(
      id: 'ubuntu',
      name: 'Ubuntu Base 24.04 Noble (~30MB)',
      descriptionAr: 'توزيعة أوبونتو الكاملة مع مدير الحزم apt ودعم شامل لأدوات التطوير والأمن السيبراني.',
      descriptionEn: 'Full Ubuntu Noble container with apt package manager and broad tooling.',
      pkgManager: 'apt',
      rootfsUrlsByArch: {
        'aarch64': 'https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.1-base-arm64.tar.gz',
        'armv7': 'https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.1-base-armhf.tar.gz',
        'x86_64': 'https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.1-base-amd64.tar.gz',
      },
    ),
  ];

  // Static PRoot binary mirrors for Android (non-root chroot execution)
  static Map<String, List<String>> get prootMirrorsByArch => {
        'aarch64': [
          'https://github.com/proot-me/proot-static-build/releases/latest/download/proot-aarch64',
          'https://github.com/VHSgunzo/proot-static/releases/latest/download/proot-aarch64',
        ],
        'armv7': [
          'https://github.com/proot-me/proot-static-build/releases/latest/download/proot-armv7a',
          'https://github.com/VHSgunzo/proot-static/releases/latest/download/proot-armv7l',
        ],
        'x86_64': [
          'https://github.com/proot-me/proot-static-build/releases/latest/download/proot-x86_64',
          'https://github.com/VHSgunzo/proot-static/releases/latest/download/proot-x86_64',
        ],
      };

  static Future<String?> findExistingProot(String filesDir) async {
    final candidates = [
      p.join(filesDir, '.101hub', 'bin', 'proot'),
      '/data/data/com.termux/files/usr/bin/proot',
      '/system/bin/proot',
      '/system/xbin/proot',
    ];
    for (final c in candidates) {
      if (await File(c).exists()) return c;
    }
    return null;
  }

  static Future<String> downloadProotBinary({
    required String filesDir,
    required String arch,
    String? customUrl,
    required void Function(String status) onProgress,
  }) async {
    final binDir = p.join(filesDir, '.101hub', 'bin');
    await Directory(binDir).create(recursive: true);
    final dest = p.join(binDir, 'proot');

    final urls = <String>[
      if (customUrl != null && customUrl.trim().isNotEmpty) customUrl.trim(),
      ...(prootMirrorsByArch[arch] ?? prootMirrorsByArch['aarch64']!),
    ];

    Object? lastErr;
    for (final url in urls) {
      try {
        onProgress('Downloading PRoot binary ($arch) from $url...');
        await ShellService.downloadFile(
          url: url,
          destPath: dest,
          executable: true,
          onProgress: onProgress,
        );
        final sz = await File(dest).length();
        if (sz > 50000) {
          await ShellService.setFileExecutable(dest);
          onProgress('PRoot ready at $dest (${(sz / 1024).toStringAsFixed(0)} KB)');
          return dest;
        }
      } catch (e) {
        lastErr = e;
      }
    }
    throw Exception('Unable to download PRoot binary automatically: $lastErr');
  }

  static Future<ShellConfig> bootstrapLinuxEnvironment({
    required DistroProfile distro,
    required ShellConfig currentConfig,
    required Map<String, dynamic> deviceInfo,
    required bool preferRootChroot,
    String? customRootfsUrl,
    String? customProotUrl,
    required void Function(String status) onProgress,
  }) async {
    final filesDir = deviceInfo['filesDir'] as String? ?? '';
    final abi = deviceInfo['abi'] as String? ?? 'arm64-v8a';
    final hasSu = deviceInfo['hasSu'] == true;
    final arch = normalizeArch(abi);

    final rootfsDir = p.join(filesDir, 'rootfs_${distro.id}_$arch');
    final rootfsUrl = (customRootfsUrl != null && customRootfsUrl.trim().isNotEmpty)
        ? customRootfsUrl.trim()
        : (distro.rootfsUrlsByArch[arch] ?? distro.rootfsUrlsByArch['aarch64']!);

    await ShellService.downloadAndExtractTarGz(
      url: rootfsUrl,
      destDir: rootfsDir,
      onProgress: onProgress,
    );

    // Ensure DNS & basic directories exist inside RootFS
    final etcDir = Directory(p.join(rootfsDir, 'etc'));
    await etcDir.create(recursive: true);
    await File(p.join(etcDir.path, 'resolv.conf')).writeAsString('nameserver 1.1.1.1\nnameserver 8.8.8.8\n');
    await Directory(p.join(rootfsDir, 'tmp')).create(recursive: true);
    await Directory(p.join(rootfsDir, 'workspace')).create(recursive: true);

    String prootPath = currentConfig.prootPath;
    ShellMode targetMode;

    if (preferRootChroot && hasSu) {
      targetMode = ShellMode.rootChroot;
    } else {
      targetMode = ShellMode.proot;
      final existing = await findExistingProot(filesDir);
      if (existing != null) {
        prootPath = existing;
        onProgress('Found PRoot at $existing');
      } else {
        prootPath = await downloadProotBinary(
          filesDir: filesDir,
          arch: arch,
          customUrl: customProotUrl,
          onProgress: onProgress,
        );
      }
    }

    final updated = currentConfig.copyWith(
      mode: targetMode,
      rootfsPath: rootfsDir,
      prootPath: prootPath,
      distroName: distro.id,
    );
    onProgress('Environment ${distro.name} configured in ${updated.modeDisplayName} mode!');
    return updated;
  }

  static Future<Map<String, String>> probeInstalledTools({
    required ShellConfig config,
    required String projectDir,
  }) async {
    const tools = [
      'python3',
      'pip3',
      'node',
      'npm',
      'gcc',
      'g++',
      'clang',
      'go',
      'rustc',
      'cargo',
      'javac',
      'php',
      'ruby',
      'perl',
      'lua',
      'git',
      'curl',
      'wget',
      'nmap',
      'tcpdump',
      'sqlmap',
      'hydra',
      'openssl',
      'sqlite3',
      'whois',
      'dig',
      'nc',
      'socat',
      'busybox',
      'radare2',
      'apk',
      'apt-get',
      'pkg',
    ];

    final checkScript = tools.map((t) => 'echo "$t=\$(command -v $t 2>/dev/null)"').join('; ');
    final res = await ShellService.exec(
      command: checkScript,
      workingDir: projectDir,
      config: config,
      timeoutSec: 25,
    );

    final map = <String, String>{};
    for (final line in res.stdout.split('\n')) {
      final idx = line.indexOf('=');
      if (idx > 0) {
        final name = line.substring(0, idx).trim();
        final path = line.substring(idx + 1).trim();
        map[name] = path;
      }
    }
    return map;
  }

  static Future<ShellResult> installPackages({
    required List<String> packages,
    required ShellConfig config,
    required String projectDir,
    String? managerOverride,
  }) async {
    final pkgList = packages.map((e) => e.trim()).where((e) => e.isNotEmpty).join(' ');
    if (pkgList.isEmpty) {
      return const ShellResult(exitCode: -1, stdout: '', stderr: 'No packages specified');
    }

    String cmd;
    switch (managerOverride) {
      case 'pip':
        cmd = 'pip3 install --break-system-packages $pkgList 2>&1 || pip3 install $pkgList';
        break;
      case 'npm':
        cmd = 'npm install -g $pkgList';
        break;
      case 'cargo':
        cmd = 'cargo install $pkgList';
        break;
      case 'go':
        cmd = packages.map((p) => 'go install $p').join(' && ');
        break;
      case 'apk':
        cmd = 'apk update && apk add --no-cache $pkgList';
        break;
      case 'apt':
        cmd = 'DEBIAN_FRONTEND=noninteractive apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y $pkgList';
        break;
      case 'pkg':
        cmd = 'pkg update -y && pkg install -y $pkgList';
        break;
      default:
        // Auto-detect package manager in current shell environment
        cmd = '''
if command -v apk >/dev/null 2>&1; then
  apk update && apk add --no-cache $pkgList
elif command -v apt-get >/dev/null 2>&1; then
  DEBIAN_FRONTEND=noninteractive apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y $pkgList
elif command -v pkg >/dev/null 2>&1; then
  pkg update -y && pkg install -y $pkgList
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y $pkgList
elif command -v pacman >/dev/null 2>&1; then
  pacman -Sy --noconfirm $pkgList
else
  echo "No Linux package manager (apk/apt-get/pkg) found in current mode (${config.mode.name})."
  echo "Enable PRoot Linux, Termux, or Root Chroot in Environments tab first."
  exit 127
fi
''';
    }

    return ShellService.exec(
      command: cmd,
      workingDir: projectDir,
      config: config,
      timeoutSec: 300,
    );
  }
}
