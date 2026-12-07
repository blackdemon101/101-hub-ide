import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/shell_config.dart';
import 'shell_service.dart';

class CodeRunResult {
  final bool isWebPreview;
  final String? htmlContent;
  final String? previewTitle;
  final String output;
  final int exitCode;

  const CodeRunResult({
    this.isWebPreview = false,
    this.htmlContent,
    this.previewTitle,
    required this.output,
    required this.exitCode,
  });
}

class CodeRunner {
  static String? buildShellCommandForFile(
    String filePath,
    String projectDir, {
    String extraArgs = '',
  }) {
    final ext = p.extension(filePath).toLowerCase();
    final rel = p.relative(filePath, from: projectDir);
    final baseNoExt = p.basenameWithoutExtension(filePath);
    final dirRel = p.dirname(rel);
    final argsSuffix = extraArgs.trim().isEmpty ? '' : ' ${extraArgs.trim()}';

    switch (ext) {
      case '.py':
        return 'python3 "$rel"$argsSuffix';
      case '.js':
      case '.mjs':
      case '.cjs':
        return 'node "$rel"$argsSuffix';
      case '.ts':
        return '(command -v tsx >/dev/null && tsx "$rel"$argsSuffix) || (command -v ts-node >/dev/null && ts-node "$rel"$argsSuffix) || (command -v bun >/dev/null && bun run "$rel"$argsSuffix) || deno run --allow-all "$rel"$argsSuffix';
      case '.java':
        return 'javac "$rel" && java -cp "$dirRel" "$baseNoExt"$argsSuffix';
      case '.kt':
        return 'kotlinc "$rel" -include-runtime -d "/tmp/$baseNoExt.jar" && java -jar "/tmp/$baseNoExt.jar"$argsSuffix';
      case '.c':
        return '(command -v gcc >/dev/null && gcc "$rel" -o "/tmp/$baseNoExt.out" || clang "$rel" -o "/tmp/$baseNoExt.out") && "/tmp/$baseNoExt.out"$argsSuffix';
      case '.cpp':
      case '.cc':
      case '.cxx':
        return '(command -v g++ >/dev/null && g++ "$rel" -o "/tmp/$baseNoExt.out" || clang++ "$rel" -o "/tmp/$baseNoExt.out") && "/tmp/$baseNoExt.out"$argsSuffix';
      case '.rs':
        return 'rustc "$rel" -o "/tmp/$baseNoExt.out" && "/tmp/$baseNoExt.out"$argsSuffix';
      case '.go':
        return 'go run "$rel"$argsSuffix';
      case '.rb':
        return 'ruby "$rel"$argsSuffix';
      case '.php':
        return 'php "$rel"$argsSuffix';
      case '.sh':
      case '.bash':
        return '(command -v bash >/dev/null && bash "$rel"$argsSuffix) || sh "$rel"$argsSuffix';
      case '.dart':
        return 'dart run "$rel"$argsSuffix';
      case '.pl':
        return 'perl "$rel"$argsSuffix';
      case '.lua':
        return 'lua "$rel"$argsSuffix';
      case '.r':
        return 'Rscript "$rel"$argsSuffix';
      case '.sql':
        return 'sqlite3 "${p.join(projectDir, 'workspace.db')}" < "$rel"';
      default:
        return null;
    }
  }

  static Future<CodeRunResult> runFile({
    required String filePath,
    required String projectDir,
    required ShellConfig shellConfig,
    String extraArgs = '',
  }) async {
    final ext = p.extension(filePath).toLowerCase();
    final file = File(filePath);
    if (!await file.exists()) {
      return const CodeRunResult(output: 'File not found.', exitCode: -1);
    }

    if (ext == '.html' || ext == '.htm') {
      final html = await file.readAsString();
      return CodeRunResult(
        isWebPreview: true,
        htmlContent: html,
        previewTitle: p.basename(filePath),
        output: 'Opened live HTML preview.',
        exitCode: 0,
      );
    }

    if (ext == '.json') {
      try {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        const encoder = JsonEncoder.withIndent('  ');
        return CodeRunResult(
          output: 'Valid JSON\n\n${encoder.convert(decoded)}',
          exitCode: 0,
        );
      } catch (e) {
        return CodeRunResult(output: 'JSON Syntax Error:\n$e', exitCode: 1);
      }
    }

    if (ext == '.apk') {
      final info = await ShellService.inspectApkNative(filePath);
      const encoder = JsonEncoder.withIndent('  ');
      return CodeRunResult(
        output: 'APK Inspection:\n${encoder.convert(info)}',
        exitCode: info.containsKey('error') ? 1 : 0,
      );
    }

    final cmd = buildShellCommandForFile(filePath, projectDir, extraArgs: extraArgs);
    if (cmd == null) {
      return CodeRunResult(
        output: 'Extension $ext cannot be run directly. Open Terminal or use AI Agent.',
        exitCode: -1,
      );
    }

    final res = await ShellService.exec(
      command: cmd,
      workingDir: projectDir,
      config: shellConfig,
      timeoutSec: 180,
    );

    final out = res.combinedOutput;
    if (res.exitCode != 0 &&
        (out.contains('not found') || out.contains('No such file') || res.exitCode == 127)) {
      return CodeRunResult(
        output: '$out\n\n[Hint] Required runtime/compiler is missing in current mode (${shellConfig.modeDisplayName}).\n'
            'Go to Environments tab or ask AI Agent to install the required toolchain.',
        exitCode: res.exitCode,
      );
    }

    return CodeRunResult(
      output: out.isEmpty ? '(Executed with exit code 0, no output)' : out,
      exitCode: res.exitCode,
    );
  }
}
