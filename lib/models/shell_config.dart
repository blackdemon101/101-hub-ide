enum ShellMode {
  sandbox,
  proot,
  termux,
  shizuku,
  rootShell,
  rootChroot,
}

class ShellConfig {
  final ShellMode mode;
  final String rootfsPath;
  final String prootPath;
  final String rishPath;
  final String distroName;
  final bool unrestrictedAgent;
  final int maxAgentSteps;
  final String customSystemPrompt;

  const ShellConfig({
    this.mode = ShellMode.sandbox,
    this.rootfsPath = '',
    this.prootPath = '',
    this.rishPath = '',
    this.distroName = 'alpine',
    this.unrestrictedAgent = true,
    this.maxAgentSteps = 18,
    this.customSystemPrompt = '',
  });

  bool get isRootMode => mode == ShellMode.rootShell || mode == ShellMode.rootChroot;

  String get modeDisplayName {
    switch (mode) {
      case ShellMode.sandbox:
        return 'Sandbox';
      case ShellMode.proot:
        return 'PRoot Linux';
      case ShellMode.termux:
        return 'Termux';
      case ShellMode.shizuku:
        return 'Shizuku';
      case ShellMode.rootShell:
        return 'Root (su)';
      case ShellMode.rootChroot:
        return 'Root Chroot';
    }
  }

  ShellConfig copyWith({
    ShellMode? mode,
    String? rootfsPath,
    String? prootPath,
    String? rishPath,
    String? distroName,
    bool? unrestrictedAgent,
    int? maxAgentSteps,
    String? customSystemPrompt,
  }) {
    return ShellConfig(
      mode: mode ?? this.mode,
      rootfsPath: rootfsPath ?? this.rootfsPath,
      prootPath: prootPath ?? this.prootPath,
      rishPath: rishPath ?? this.rishPath,
      distroName: distroName ?? this.distroName,
      unrestrictedAgent: unrestrictedAgent ?? this.unrestrictedAgent,
      maxAgentSteps: maxAgentSteps ?? this.maxAgentSteps,
      customSystemPrompt: customSystemPrompt ?? this.customSystemPrompt,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'rootfsPath': rootfsPath,
        'prootPath': prootPath,
        'rishPath': rishPath,
        'distroName': distroName,
        'unrestrictedAgent': unrestrictedAgent,
        'maxAgentSteps': maxAgentSteps,
        'customSystemPrompt': customSystemPrompt,
      };

  factory ShellConfig.fromJson(Map<String, dynamic> json) {
    return ShellConfig(
      mode: ShellMode.values.firstWhere(
        (e) => e.name == json['mode'],
        orElse: () => ShellMode.sandbox,
      ),
      rootfsPath: json['rootfsPath'] as String? ?? '',
      prootPath: json['prootPath'] as String? ?? '',
      rishPath: json['rishPath'] as String? ?? '',
      distroName: json['distroName'] as String? ?? 'alpine',
      unrestrictedAgent: json['unrestrictedAgent'] as bool? ?? true,
      maxAgentSteps: (json['maxAgentSteps'] as num?)?.toInt() ?? 18,
      customSystemPrompt: json['customSystemPrompt'] as String? ?? '',
    );
  }
}

class ShellResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const ShellResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  String get combinedOutput {
    final buf = StringBuffer();
    if (stdout.isNotEmpty) buf.write(stdout);
    if (stderr.isNotEmpty) {
      if (buf.isNotEmpty && !stdout.endsWith('\n')) buf.writeln();
      buf.write(stderr);
    }
    return buf.toString().trimRight();
  }
}

class BackgroundTaskStatus {
  final bool found;
  final String id;
  final String command;
  final String mode;
  final bool finished;
  final int exitCode;
  final String log;
  final int startedAtMs;

  const BackgroundTaskStatus({
    required this.found,
    this.id = '',
    this.command = '',
    this.mode = '',
    this.finished = false,
    this.exitCode = -999,
    this.log = '',
    this.startedAtMs = 0,
  });

  factory BackgroundTaskStatus.fromMap(Map<String, dynamic> map) {
    return BackgroundTaskStatus(
      found: map['found'] as bool? ?? false,
      id: map['id'] as String? ?? '',
      command: map['command'] as String? ?? '',
      mode: map['mode'] as String? ?? '',
      finished: map['finished'] as bool? ?? false,
      exitCode: (map['exitCode'] as num?)?.toInt() ?? -999,
      log: map['log'] as String? ?? '',
      startedAtMs: (map['startedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}
