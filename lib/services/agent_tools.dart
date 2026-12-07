import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import '../models/shell_config.dart';
import 'code_runner.dart';
import 'cyber_engine.dart';
import 'env_manager_service.dart';
import 'shell_service.dart';

class ToolExecutionResult {
  final String toolName;
  final String summary;
  final String output;
  final bool success;

  const ToolExecutionResult({
    required this.toolName,
    required this.summary,
    required this.output,
    required this.success,
  });
}

class AgentTools {
  static String _resolvePath(String projectDir, String relativeOrAbs) {
    if (relativeOrAbs.trim().isEmpty || relativeOrAbs.trim() == '.') return p.normalize(projectDir);
    if (p.isAbsolute(relativeOrAbs)) return p.normalize(relativeOrAbs);
    return p.normalize(p.join(projectDir, relativeOrAbs));
  }

  static ShellMode? _parseMode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    switch (raw.trim().toLowerCase()) {
      case 'sandbox':
        return ShellMode.sandbox;
      case 'proot':
        return ShellMode.proot;
      case 'termux':
        return ShellMode.termux;
      case 'shizuku':
        return ShellMode.shizuku;
      case 'root':
      case 'rootshell':
      case 'root_shell':
        return ShellMode.rootShell;
      case 'chroot':
      case 'rootchroot':
      case 'root_chroot':
        return ShellMode.rootChroot;
      default:
        return null;
    }
  }

  static Future<ToolExecutionResult> execute({
    required String name,
    required Map<String, dynamic> args,
    required String projectDir,
    required ShellConfig shellConfig,
    void Function()? onFilesChanged,
    void Function(ShellConfig updated)? onShellConfigUpdated,
  }) async {
    try {
      switch (name) {
        case 'get_device_environment':
          final info = await ShellService.getDeviceInfo();
          final stats = await ShellService.readSystemStats();
          final tools = await EnvManagerService.probeInstalledTools(
            config: shellConfig,
            projectDir: projectDir,
          );
          final installedTools = tools.entries.where((e) => e.value.isNotEmpty).map((e) => '${e.key}: ${e.value}').toList();
          final payload = {
            'device': info,
            'stats': stats,
            'activeShellConfig': shellConfig.toJson(),
            'installedTools': installedTools,
          };
          const enc = JsonEncoder.withIndent('  ');
          return ToolExecutionResult(
            toolName: name,
            summary: 'Environment Inspection (Root=${info['hasSu']}, ABI=${info['abi']}, Tools=${installedTools.length})',
            output: enc.convert(payload),
            success: true,
          );

        case 'list_files':
          final target = _resolvePath(projectDir, (args['path'] as String?) ?? '.');
          final recursive = args['recursive'] == true;
          final dir = Directory(target);
          if (!await dir.exists()) {
            return ToolExecutionResult(
              toolName: name,
              summary: 'Directory Not Found: $target',
              output: 'Error: Directory does not exist: $target',
              success: false,
            );
          }
          final entities = await dir.list(recursive: recursive, followLinks: false).toList();
          entities.sort((a, b) => a.path.compareTo(b.path));
          final lines = entities.take(250).map((e) {
            final isDir = e is Directory;
            final rel = p.relative(e.path, from: projectDir);
            return '${isDir ? "[DIR]" : "[FILE]"} $rel';
          }).toList();
          if (entities.length > 250) {
            lines.add('... (${entities.length - 250} additional entries)');
          }
          return ToolExecutionResult(
            toolName: name,
            summary: 'Listed ${entities.length} entries in $target',
            output: lines.isEmpty ? '(empty directory)' : lines.join('\n'),
            success: true,
          );

        case 'read_file':
          final rel = args['path'] as String? ?? '';
          if (rel.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'read_file',
              summary: 'Missing Path Parameter',
              output: 'Error: path is required',
              success: false,
            );
          }
          final file = File(_resolvePath(projectDir, rel));
          if (!await file.exists()) {
            return ToolExecutionResult(
              toolName: name,
              summary: 'File Not Found: $rel',
              output: 'Error: File not found: ${file.path}',
              success: false,
            );
          }
          final lines = await file.readAsLines();
          final startLine = ((args['startLine'] as num?)?.toInt() ?? 1).clamp(1, lines.isEmpty ? 1 : lines.length);
          final endLine = ((args['endLine'] as num?)?.toInt() ?? lines.length).clamp(startLine, lines.isEmpty ? 1 : lines.length);
          final slice = lines.isEmpty ? '' : lines.sublist(startLine - 1, endLine).join('\n');
          final clipped = slice.length > 20000 ? '${slice.substring(0, 20000)}\n... [truncated]' : slice;
          return ToolExecutionResult(
            toolName: name,
            summary: 'Read $rel (L$startLine-$endLine)',
            output: clipped,
            success: true,
          );

        case 'write_file':
          final rel = args['path'] as String? ?? '';
          final content = args['content'] as String? ?? '';
          if (rel.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'write_file',
              summary: 'Missing Path Parameter',
              output: 'Error: path is required',
              success: false,
            );
          }
          final file = File(_resolvePath(projectDir, rel));
          await file.parent.create(recursive: true);
          await file.writeAsString(content);
          onFilesChanged?.call();
          return ToolExecutionResult(
            toolName: name,
            summary: 'Write: $rel (${content.length} chars)',
            output: 'Successfully wrote ${file.path}',
            success: true,
          );

        case 'edit_file':
          final rel = args['path'] as String? ?? '';
          final findStr = args['find'] as String? ?? '';
          final replaceStr = args['replace'] as String? ?? '';
          if (rel.isEmpty || findStr.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'edit_file',
              summary: 'Incomplete Patch Parameters',
              output: 'Error: path and find are required',
              success: false,
            );
          }
          final file = File(_resolvePath(projectDir, rel));
          if (!await file.exists()) {
            return ToolExecutionResult(
              toolName: name,
              summary: 'File Not Found: $rel',
              output: 'Error: File not found: ${file.path}',
              success: false,
            );
          }
          final original = await file.readAsString();
          if (!original.contains(findStr)) {
            return ToolExecutionResult(
              toolName: name,
              summary: 'Target Segment Not Found in $rel',
              output: 'Error: target text not found in $rel',
              success: false,
            );
          }
          final updated = original.replaceFirst(findStr, replaceStr);
          await file.writeAsString(updated);
          onFilesChanged?.call();
          return ToolExecutionResult(
            toolName: name,
            summary: 'Patched $rel',
            output: 'Successfully patched ${file.path}',
            success: true,
          );

        case 'delete_file':
          final rel = args['path'] as String? ?? '';
          final target = _resolvePath(projectDir, rel);
          final file = File(target);
          final dir = Directory(target);
          if (await file.exists()) {
            await file.delete();
            onFilesChanged?.call();
            return ToolExecutionResult(
              toolName: name,
              summary: 'Deleted File: $rel',
              output: 'Deleted file $target',
              success: true,
            );
          } else if (await dir.exists()) {
            await dir.delete(recursive: true);
            onFilesChanged?.call();
            return ToolExecutionResult(
              toolName: name,
              summary: 'Deleted Directory: $rel',
              output: 'Deleted directory $target',
              success: true,
            );
          }
          return ToolExecutionResult(
            toolName: name,
            summary: 'Target Not Found: $rel',
            output: 'Not found: $target',
            success: false,
          );

        case 'search_code':
          final query = args['query'] as String? ?? '';
          final targetDir = _resolvePath(projectDir, (args['path'] as String?) ?? '.');
          if (query.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'search_code',
              summary: 'Empty Query',
              output: 'Error: query is required',
              success: false,
            );
          }
          final rx = RegExp(query, caseSensitive: false);
          final dir = Directory(targetDir);
          if (!await dir.exists()) {
            return ToolExecutionResult(
              toolName: name,
              summary: 'Directory Not Found',
              output: 'Directory not found: $targetDir',
              success: false,
            );
          }
          final hits = <String>[];
          await for (final entity in dir.list(recursive: true, followLinks: false)) {
            if (entity is! File) continue;
            if ((await entity.length()) > 512000) continue;
            try {
              final lines = await entity.readAsLines();
              for (int i = 0; i < lines.length; i++) {
                if (rx.hasMatch(lines[i])) {
                  hits.add('${p.relative(entity.path, from: projectDir)}:${i + 1}: ${lines[i].trim()}');
                  if (hits.length >= 120) break;
                }
              }
            } catch (_) {}
            if (hits.length >= 120) break;
          }
          return ToolExecutionResult(
            toolName: name,
            summary: 'Code Search "$query" (${hits.length} hits)',
            output: hits.isEmpty ? 'No matches found.' : hits.join('\n'),
            success: true,
          );

        case 'run_code_file':
          final rel = args['path'] as String? ?? '';
          final extraArgs = args['args'] as String? ?? '';
          final fullPath = _resolvePath(projectDir, rel);
          final runRes = await CodeRunner.runFile(
            filePath: fullPath,
            projectDir: projectDir,
            shellConfig: shellConfig,
            extraArgs: extraArgs,
          );
          return ToolExecutionResult(
            toolName: name,
            summary: 'Execute $rel (exit=${runRes.exitCode})',
            output: runRes.output,
            success: runRes.exitCode == 0,
          );

        case 'run_command':
          final cmd = args['command'] as String? ?? '';
          final overrideMode = _parseMode(args['mode'] as String?);
          final timeoutSec = (args['timeoutSec'] as num?)?.toInt() ?? 120;
          if (cmd.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'run_command',
              summary: 'Empty Command',
              output: 'Error: command is required',
              success: false,
            );
          }
          final res = await ShellService.exec(
            command: cmd,
            workingDir: projectDir,
            config: shellConfig,
            overrideMode: overrideMode,
            timeoutSec: timeoutSec,
          );
          onFilesChanged?.call();
          final out = res.combinedOutput;
          final clipped = out.length > 16000 ? '${out.substring(0, 16000)}\n...[truncated]' : out;
          return ToolExecutionResult(
            toolName: name,
            summary: '[${(overrideMode ?? shellConfig.mode).name}] $cmd (exit=${res.exitCode})',
            output: 'exitCode: ${res.exitCode}\n$clipped',
            success: res.exitCode == 0,
          );

        case 'run_root_command':
          final cmd = args['command'] as String? ?? '';
          if (cmd.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'run_root_command',
              summary: 'Empty Command',
              output: 'Error: command is required',
              success: false,
            );
          }
          final dev = await ShellService.getDeviceInfo();
          if (dev['hasSu'] != true) {
            return const ToolExecutionResult(
              toolName: 'run_root_command',
              summary: 'Root Unavailable (su not present)',
              output: 'Device is non-rooted. Utilize PRoot, Termux, Shizuku, or Sandbox mode instead.',
              success: false,
            );
          }
          final res = await ShellService.exec(
            command: cmd,
            workingDir: projectDir,
            config: shellConfig,
            overrideMode: ShellMode.rootShell,
            timeoutSec: (args['timeoutSec'] as num?)?.toInt() ?? 120,
          );
          onFilesChanged?.call();
          final out = res.combinedOutput;
          final clipped = out.length > 16000 ? '${out.substring(0, 16000)}\n...[truncated]' : out;
          return ToolExecutionResult(
            toolName: name,
            summary: '[ROOT] $cmd (exit=${res.exitCode})',
            output: 'exitCode: ${res.exitCode}\n$clipped',
            success: res.exitCode == 0,
          );

        case 'start_background_task':
          final cmd = args['command'] as String? ?? '';
          final overrideMode = _parseMode(args['mode'] as String?);
          if (cmd.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'start_background_task',
              summary: 'Empty Command',
              output: 'Error: command is required',
              success: false,
            );
          }
          final res = await ShellService.startTask(
            command: cmd,
            workingDir: projectDir,
            config: shellConfig,
            overrideMode: overrideMode,
          );
          final started = res['started'] == true;
          return ToolExecutionResult(
            toolName: name,
            summary: started ? 'Started Background Task: ${res['taskId']}' : 'Failed to Start Background Task',
            output: jsonEncode(res),
            success: started,
          );

        case 'check_background_task':
          final taskId = args['taskId'] as String? ?? '';
          if (taskId.isEmpty) {
            final list = await ShellService.listTasks();
            return ToolExecutionResult(
              toolName: name,
              summary: 'Background Tasks (${list.length})',
              output: const JsonEncoder.withIndent('  ').convert(list),
              success: true,
            );
          }
          final st = await ShellService.getTaskStatus(taskId);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Task $taskId Status (finished=${st.finished})',
            output: 'found=${st.found}, finished=${st.finished}, exitCode=${st.exitCode}\n--- LOG ---\n${st.log}',
            success: st.found,
          );

        case 'kill_background_task':
          final taskId = args['taskId'] as String? ?? '';
          final ok = await ShellService.killTask(taskId);
          return ToolExecutionResult(
            toolName: name,
            summary: ok ? 'Terminated Task $taskId' : 'Task Not Found',
            output: ok ? 'Killed task $taskId' : 'Task not found: $taskId',
            success: ok,
          );

        case 'install_linux_env':
          final distroId = (args['distro'] as String? ?? 'alpine').toLowerCase();
          final preferRootChroot = args['preferRootChroot'] == true;
          final customRootfsUrl = args['rootfsUrl'] as String?;
          final customProotUrl = args['prootUrl'] as String?;
          final distro = EnvManagerService.distros.firstWhere(
            (d) => d.id == distroId,
            orElse: () => EnvManagerService.distros.first,
          );
          final deviceInfo = await ShellService.getDeviceInfo();
          final logs = StringBuffer();
          final newCfg = await EnvManagerService.bootstrapLinuxEnvironment(
            distro: distro,
            currentConfig: shellConfig,
            deviceInfo: deviceInfo,
            preferRootChroot: preferRootChroot,
            customRootfsUrl: customRootfsUrl,
            customProotUrl: customProotUrl,
            onProgress: (st) => logs.writeln(st),
          );
          onShellConfigUpdated?.call(newCfg);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Provisioned ${distro.id} (${newCfg.modeDisplayName})',
            output: '${logs.toString()}\nActive Config: ${jsonEncode(newCfg.toJson())}',
            success: true,
          );

        case 'install_packages':
          final rawPkgs = args['packages'];
          final List<String> pkgs = rawPkgs is List
              ? rawPkgs.map((e) => e.toString()).toList()
              : (rawPkgs?.toString().split(RegExp(r'[,\s]+')) ?? []);
          final manager = args['manager'] as String?;
          final res = await EnvManagerService.installPackages(
            packages: pkgs,
            config: shellConfig,
            projectDir: projectDir,
            managerOverride: manager,
          );
          final out = res.combinedOutput;
          final clipped = out.length > 14000 ? '${out.substring(0, 14000)}\n...[truncated]' : out;
          return ToolExecutionResult(
            toolName: name,
            summary: 'Install Packages: ${pkgs.join(', ')} (exit=${res.exitCode})',
            output: 'exitCode: ${res.exitCode}\n$clipped',
            success: res.exitCode == 0,
          );

        case 'download_file':
          final url = args['url'] as String? ?? '';
          final relDest = args['path'] as String? ?? p.basename(Uri.tryParse(url)?.path ?? 'downloaded.bin');
          final executable = args['executable'] == true;
          if (url.isEmpty) {
            return const ToolExecutionResult(
              toolName: 'download_file',
              summary: 'Missing URL',
              output: 'Error: url is required',
              success: false,
            );
          }
          final dest = _resolvePath(projectDir, relDest);
          final size = await ShellService.downloadFile(
            url: url,
            destPath: dest,
            executable: executable,
          );
          onFilesChanged?.call();
          return ToolExecutionResult(
            toolName: name,
            summary: 'Downloaded $relDest ($size B)',
            output: 'Downloaded $size bytes to $dest (executable=$executable)',
            success: true,
          );

        case 'archive_ops':
          final action = args['action'] as String? ?? 'zip';
          final src = _resolvePath(projectDir, args['source'] as String? ?? '.');
          final dest = _resolvePath(projectDir, args['dest'] as String? ?? 'archive.zip');
          if (action == 'zip') {
            final enc = ZipFileEncoder();
            enc.create(dest);
            if (await Directory(src).exists()) {
              await enc.addDirectory(Directory(src));
            } else if (await File(src).exists()) {
              await enc.addFile(File(src));
            }
            enc.close();
            onFilesChanged?.call();
            return ToolExecutionResult(
              toolName: name,
              summary: 'Archived to ${p.basename(dest)}',
              output: 'Created ZIP archive at $dest',
              success: true,
            );
          } else {
            final bytes = await File(src).readAsBytes();
            final archive = ZipDecoder().decodeBytes(bytes);
            for (final f in archive) {
              final outPath = p.normalize(p.join(dest, f.name));
              if (f.isFile) {
                final outFile = File(outPath);
                await outFile.parent.create(recursive: true);
                await outFile.writeAsBytes(f.content as List<int>);
              } else {
                await Directory(outPath).create(recursive: true);
              }
            }
            onFilesChanged?.call();
            return ToolExecutionResult(
              toolName: name,
              summary: 'Extracted ${archive.length} entries to ${p.basename(dest)}',
              output: 'Extracted $src into $dest',
              success: true,
            );
          }

        case 'fetch_url':
        case 'http_request':
          final url = args['url'] as String? ?? '';
          final method = (args['method'] as String? ?? 'GET').toUpperCase();
          final bodyStr = args['body'] as String?;
          final customHeaders = (args['headers'] as Map<String, dynamic>?)
                  ?.map((k, v) => MapEntry(k, v.toString())) ??
              {};
          if (url.isEmpty) {
            return ToolExecutionResult(
              toolName: name,
              summary: 'Missing URL',
              output: 'Error: url is required',
              success: false,
            );
          }
          final uri = Uri.parse(url.startsWith('http') ? url : 'https://$url');
          final req = http.Request(method, uri);
          req.headers['User-Agent'] = '101-HUB-IDE/3.0';
          req.headers.addAll(customHeaders);
          if (bodyStr != null) req.body = bodyStr;
          final streamed = await req.send().timeout(const Duration(seconds: 25));
          final respBytes = await streamed.stream.toBytes();
          final body = utf8.decode(respBytes, allowMalformed: true);
          final clipped = body.length > 14000 ? '${body.substring(0, 14000)}\n...[truncated]' : body;
          return ToolExecutionResult(
            toolName: name,
            summary: '$method $uri -> HTTP ${streamed.statusCode}',
            output: 'Status: ${streamed.statusCode}\nHeaders: ${streamed.headers}\n\nBody:\n$clipped',
            success: streamed.statusCode >= 200 && streamed.statusCode < 400,
          );

        case 'scan_ports':
          final host = args['host'] as String? ?? '127.0.0.1';
          final rawPorts = args['ports'];
          List<int> ports;
          if (rawPorts is List) {
            ports = rawPorts.map((e) => (e as num).toInt()).toList();
          } else if (rawPorts is String) {
            ports = CyberEngine.parsePortSpec(rawPorts);
          } else {
            ports = [21, 22, 23, 25, 53, 80, 110, 139, 143, 443, 445, 3306, 3389, 5432, 5555, 6379, 8080, 8443];
          }
          final out = await CyberEngine.scanPorts(host: host, ports: ports);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Port Audit: $host (${ports.length} ports)',
            output: out,
            success: true,
          );

        case 'discover_lan':
          final out = await CyberEngine.discoverLan(
            shellConfig: shellConfig,
            projectDir: projectDir,
            deepSweep: args['deepSweep'] != false,
          );
          return ToolExecutionResult(
            toolName: name,
            summary: 'LAN Topology & Host Discovery',
            output: out,
            success: true,
          );

        case 'ping_latency':
          final host = args['host'] as String? ?? '1.1.1.1';
          final port = (args['port'] as num?)?.toInt() ?? 443;
          final count = (args['count'] as num?)?.toInt() ?? 5;
          final out = await CyberEngine.tcpPingBenchmark(host, port, count: count);
          return ToolExecutionResult(
            toolName: name,
            summary: 'TCP RTT Benchmark: $host:$port',
            output: out,
            success: true,
          );

        case 'subnet_calc':
          final cidr = args['cidr'] as String? ?? '192.168.1.0/24';
          final out = CyberEngine.calculateSubnet(cidr);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Subnet Calculation: $cidr',
            output: out,
            success: true,
          );

        case 'dns_lookup':
          final domain = args['domain'] as String? ?? args['host'] as String? ?? '';
          final out = await CyberEngine.dnsLookup(domain);
          return ToolExecutionResult(
            toolName: name,
            summary: 'DNS Records: $domain',
            output: out,
            success: true,
          );

        case 'whois_rdap':
          final target = args['target'] as String? ?? '';
          final out = await CyberEngine.rdapWhoisLookup(target);
          return ToolExecutionResult(
            toolName: name,
            summary: 'RDAP & GeoIP: $target',
            output: out,
            success: true,
          );

        case 'ssl_audit':
          final host = args['host'] as String? ?? '';
          final port = (args['port'] as num?)?.toInt() ?? 443;
          final out = await CyberEngine.sslAudit(host, port: port);
          return ToolExecutionResult(
            toolName: name,
            summary: 'SSL/TLS Audit: $host:$port',
            output: out,
            success: true,
          );

        case 'web_security_audit':
          final url = args['url'] as String? ?? '';
          final out = await CyberEngine.httpSecurityAudit(url);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Web Security Audit: $url',
            output: out,
            success: true,
          );

        case 'dir_fuzz':
          final url = args['url'] as String? ?? '';
          final paths = (args['paths'] as List<dynamic>?)?.map((e) => e.toString()).toList();
          final out = await CyberEngine.dirFuzz(url, customPaths: paths);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Path Enumeration: $url',
            output: out,
            success: true,
          );

        case 'subdomain_enum':
          final domain = args['domain'] as String? ?? '';
          final out = await CyberEngine.subdomainEnum(domain);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Subdomain Enum: $domain',
            output: out,
            success: true,
          );

        case 'scan_secrets':
          final target = _resolvePath(projectDir, (args['path'] as String?) ?? '.');
          final out = await CyberEngine.scanDirectoryForSecrets(target);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Workspace SAST & Secret Audit',
            output: out,
            success: true,
          );

        case 'full_recon':
          final target = args['target'] as String? ?? '';
          final out = await CyberEngine.runFullReconPipeline(
            target: target,
            shellConfig: shellConfig,
            projectDir: projectDir,
          );
          return ToolExecutionResult(
            toolName: name,
            summary: 'Full Security Recon Report: $target',
            output: out,
            success: true,
          );

        case 'crypto_lab':
          final op = args['operation'] as String? ?? 'sha256';
          final input = args['input'] as String? ?? '';
          final key = args['key'] as String? ?? '';
          final out = CyberEngine.cryptoLab(op, input, key: key);
          return ToolExecutionResult(
            toolName: name,
            summary: 'Cryptography Operation: $op',
            output: out,
            success: true,
          );

        case 'inspect_binary':
          final rel = args['path'] as String? ?? '';
          final out = await CyberEngine.inspectBinaryFile(_resolvePath(projectDir, rel));
          return ToolExecutionResult(
            toolName: name,
            summary: 'Binary Forensics: $rel',
            output: out,
            success: true,
          );

        case 'android_inspect':
          final action = args['action'] as String? ?? 'packages';
          if (action == 'apk') {
            final apkPath = _resolvePath(projectDir, args['path'] as String? ?? '');
            final res = await ShellService.inspectApkNative(apkPath);
            return ToolExecutionResult(
              toolName: name,
              summary: 'APK Static Analysis: ${p.basename(apkPath)}',
              output: const JsonEncoder.withIndent('  ').convert(res),
              success: !res.containsKey('error'),
            );
          } else if (action == 'stats') {
            final stats = await ShellService.readSystemStats();
            return ToolExecutionResult(
              toolName: name,
              summary: 'Android Live Telemetry',
              output: const JsonEncoder.withIndent('  ').convert(stats),
              success: true,
            );
          } else {
            final includeSystem = args['includeSystem'] == true;
            final pkgs = await ShellService.getInstalledPackages(includeSystem: includeSystem);
            final filter = (args['filter'] as String? ?? '').toLowerCase();
            final filtered = filter.isEmpty
                ? pkgs.take(80).toList()
                : pkgs.where((e) =>
                    e['packageName'].toString().toLowerCase().contains(filter) ||
                    e['appName'].toString().toLowerCase().contains(filter)).take(80).toList();
            return ToolExecutionResult(
              toolName: name,
              summary: 'Android Package Enumeration (${filtered.length}/${pkgs.length})',
              output: const JsonEncoder.withIndent('  ').convert(filtered),
              success: true,
            );
          }

        default:
          return ToolExecutionResult(
            toolName: name,
            summary: 'Unregistered Tool: $name',
            output: 'Unknown tool: $name',
            success: false,
          );
      }
    } catch (e) {
      return ToolExecutionResult(
        toolName: name,
        summary: 'Execution Fault ($name)',
        output: 'Exception: $e',
        success: false,
      );
    }
  }
}
