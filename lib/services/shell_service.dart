import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import '../models/shell_config.dart';

class ShellService {
  static const _channel = MethodChannel('com.blackdemon.hub101/shell');

  static Future<Map<String, dynamic>> getDeviceInfo() async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('getDeviceInfo');
      return res?.map((k, v) => MapEntry(k.toString(), v)) ?? {};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> readSystemStats() async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('readSystemStats');
      return res?.map((k, v) => MapEntry(k.toString(), v)) ?? {};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<List<Map<String, dynamic>>> getInstalledPackages({bool includeSystem = false}) async {
    try {
      final res = await _channel.invokeMethod<List<dynamic>>(
        'getInstalledPackages',
        {'includeSystem': includeSystem},
      );
      if (res == null) return [];
      return res
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> inspectApkNative(String apkPath) async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'inspectApkNative',
        {'apkPath': apkPath},
      );
      return res?.map((k, v) => MapEntry(k.toString(), v)) ?? {};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<bool> setFileExecutable(String path) async {
    try {
      final res = await _channel.invokeMethod<bool>('setFileExecutable', {'path': path});
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static String _modeToString(ShellMode mode) {
    switch (mode) {
      case ShellMode.sandbox:
        return 'sandbox';
      case ShellMode.proot:
        return 'proot';
      case ShellMode.termux:
        return 'termux';
      case ShellMode.shizuku:
        return 'shizuku';
      case ShellMode.rootShell:
        return 'root_shell';
      case ShellMode.rootChroot:
        return 'root_chroot';
    }
  }

  static Future<ShellResult> exec({
    required String command,
    required String workingDir,
    required ShellConfig config,
    ShellMode? overrideMode,
    Map<String, String> env = const {},
    int timeoutSec = 120,
  }) async {
    final effectiveMode = overrideMode ?? config.mode;
    final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('execCommand', {
      'command': command,
      'workingDir': workingDir,
      'mode': _modeToString(effectiveMode),
      'rootfsPath': config.rootfsPath,
      'prootPath': config.prootPath,
      'rishPath': config.rishPath,
      'env': env,
      'timeoutSec': timeoutSec,
    });

    return ShellResult(
      exitCode: (res?['exitCode'] as int?) ?? -1,
      stdout: (res?['stdout'] as String?) ?? '',
      stderr: (res?['stderr'] as String?) ?? '',
    );
  }

  static Future<Map<String, dynamic>> startTask({
    required String command,
    required String workingDir,
    required ShellConfig config,
    ShellMode? overrideMode,
    Map<String, String> env = const {},
  }) async {
    final effectiveMode = overrideMode ?? config.mode;
    final res = await _channel.invokeMethod<Map<dynamic, dynamic>>('startTask', {
      'command': command,
      'workingDir': workingDir,
      'mode': _modeToString(effectiveMode),
      'rootfsPath': config.rootfsPath,
      'prootPath': config.prootPath,
      'rishPath': config.rishPath,
      'env': env,
    });
    return res?.map((k, v) => MapEntry(k.toString(), v)) ?? {'started': false};
  }

  static Future<BackgroundTaskStatus> getTaskStatus(String taskId) async {
    final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
      'getTaskStatus',
      {'taskId': taskId},
    );
    if (res == null) return const BackgroundTaskStatus(found: false);
    return BackgroundTaskStatus.fromMap(res.map((k, v) => MapEntry(k.toString(), v)));
  }

  static Future<bool> sendTaskInput(String taskId, String input) async {
    final res = await _channel.invokeMethod<bool>(
      'sendTaskInput',
      {'taskId': taskId, 'input': input},
    );
    return res ?? false;
  }

  static Future<bool> killTask(String taskId) async {
    final res = await _channel.invokeMethod<bool>('killTask', {'taskId': taskId});
    return res ?? false;
  }

  static Future<List<Map<String, dynamic>>> listTasks() async {
    final res = await _channel.invokeMethod<List<dynamic>>('listTasks');
    if (res == null) return [];
    return res
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
        .toList();
  }

  static Future<int> downloadFile({
    required String url,
    required String destPath,
    bool executable = false,
    void Function(String status)? onProgress,
  }) async {
    onProgress?.call('Downloading $url ...');
    final resp = await http.get(
      Uri.parse(url),
      headers: {'User-Agent': '101-HUB-IDE/3.0'},
    ).timeout(const Duration(minutes: 6));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('HTTP ${resp.statusCode} while downloading $url');
    }

    final outFile = File(destPath);
    await outFile.parent.create(recursive: true);
    await outFile.writeAsBytes(resp.bodyBytes);

    if (executable) {
      await setFileExecutable(destPath);
    }
    onProgress?.call('Saved ${resp.bodyBytes.length} bytes to $destPath');
    return resp.bodyBytes.length;
  }

  static Future<void> downloadAndExtractTarGz({
    required String url,
    required String destDir,
    required void Function(String status) onProgress,
  }) async {
    onProgress('Downloading package archive...');
    final response = await http.get(
      Uri.parse(url),
      headers: {'User-Agent': '101-HUB-IDE/3.0'},
    ).timeout(const Duration(minutes: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Download failed: HTTP ${response.statusCode}');
    }

    onProgress('Decompressing archive (${(response.bodyBytes.length / 1024 / 1024).toStringAsFixed(2)} MB)...');
    final lower = url.toLowerCase();
    final Archive archive;
    if (lower.endsWith('.zip')) {
      archive = ZipDecoder().decodeBytes(response.bodyBytes);
    } else {
      final gzBytes = GZipDecoder().decodeBytes(response.bodyBytes);
      archive = TarDecoder().decodeBytes(gzBytes);
    }

    onProgress('Extracting ${archive.length} entries to $destDir...');
    final outRoot = Directory(destDir);
    if (!await outRoot.exists()) {
      await outRoot.create(recursive: true);
    }

    for (final file in archive) {
      final cleanName = file.name.replaceFirst(RegExp(r'^\./'), '');
      if (cleanName.isEmpty) continue;
      final outPath = p.normalize(p.join(destDir, cleanName));
      if (!p.isWithin(destDir, outPath) && outPath != destDir) continue;

      if (file.isFile) {
        final outFile = File(outPath);
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(file.content as List<int>);
        if (cleanName.startsWith('bin/') ||
            cleanName.startsWith('sbin/') ||
            cleanName.startsWith('usr/bin/') ||
            cleanName.startsWith('usr/sbin/') ||
            cleanName.startsWith('lib/ld-')) {
          await setFileExecutable(outPath);
        }
      } else {
        await Directory(outPath).create(recursive: true);
      }
    }
    onProgress('Extraction completed successfully.');
  }
}
