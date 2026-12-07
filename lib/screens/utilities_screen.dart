import 'dart:math';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/cyber_engine.dart';
import '../theme/ide_theme.dart';

class UtilitiesScreen extends StatefulWidget {
  final S s;
  final IdePalette palette;

  const UtilitiesScreen({
    super.key,
    required this.s,
    required this.palette,
  });

  @override
  State<UtilitiesScreen> createState() => _UtilitiesScreenState();
}

class _UtilitiesScreenState extends State<UtilitiesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final TextEditingController _cidrCtrl = TextEditingController(text: '192.168.1.10/24');
  final TextEditingController _pingHostCtrl = TextEditingController(text: '1.1.1.1');
  final TextEditingController _pingPortCtrl = TextEditingController(text: '443');
  final TextEditingController _numInputCtrl = TextEditingController(text: '255');
  final TextEditingController _epochCtrl = TextEditingController(
    text: (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString(),
  );
  final TextEditingController _textA = TextEditingController(text: 'line one\nline two\nline three');
  final TextEditingController _textB = TextEditingController(text: 'line one\nline TWO\nline three\nline four');

  String _netOut = '';
  String _convOut = '';
  String _diffOut = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _netOut = CyberEngine.calculateSubnet(_cidrCtrl.text);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _convertBase() {
    final raw = _numInputCtrl.text.trim();
    int? val;
    if (raw.startsWith('0x') || raw.startsWith('0X')) {
      val = int.tryParse(raw.substring(2), radix: 16);
    } else if (raw.startsWith('0b') || raw.startsWith('0B')) {
      val = int.tryParse(raw.substring(2), radix: 2);
    } else {
      val = int.tryParse(raw);
    }
    if (val == null) {
      setState(() => _convOut = 'Invalid integer literal. Prefix 0x for hex or 0b for binary.');
      return;
    }
    final nonNullVal = val;
    setState(() {
      _convOut = '''
Decimal:     $nonNullVal
Hexadecimal: 0x${nonNullVal.toRadixString(16).toUpperCase()}
Binary:      0b${nonNullVal.toRadixString(2)}
Octal:       0o${nonNullVal.toRadixString(8)}
Bytes (KiB): ${(nonNullVal / 1024).toStringAsFixed(4)} KiB
Bytes (MiB): ${(nonNullVal / (1024 * 1024)).toStringAsFixed(6)} MiB
''';
    });
  }

  void _convertEpoch() {
    final sec = int.tryParse(_epochCtrl.text.trim());
    if (sec == null) {
      setState(() => _convOut = 'Invalid Unix epoch timestamp.');
      return;
    }
    final dtUtc = DateTime.fromMillisecondsSinceEpoch(sec * 1000, isUtc: true);
    final dtLocal = dtUtc.toLocal();
    setState(() {
      _convOut = '''
Unix Seconds: $sec
Unix Millis:  ${sec * 1000}
UTC ISO-8601: ${dtUtc.toIso8601String()}
Local Time:   ${dtLocal.toString()}
''';
    });
  }

  void _generateUuids() {
    final rnd = Random.secure();
    final list = List.generate(10, (_) {
      final b = List<int>.generate(16, (_) => rnd.nextInt(256));
      b[6] = (b[6] & 0x0F) | 0x40;
      b[8] = (b[8] & 0x3F) | 0x80;
      String hx(int i) => b[i].toRadixString(16).padLeft(2, '0');
      return '${hx(0)}${hx(1)}${hx(2)}${hx(3)}-${hx(4)}${hx(5)}-${hx(6)}${hx(7)}-${hx(8)}${hx(9)}-${hx(10)}${hx(11)}${hx(12)}${hx(13)}${hx(14)}${hx(15)}';
    });
    setState(() => _convOut = 'Generated UUID v4 Batch (10):\n${list.join('\n')}');
  }

  void _computeDiff() {
    final a = _textA.text.split('\n');
    final b = _textB.text.split('\n');
    final maxLen = max(a.length, b.length);
    final sb = StringBuffer('=== Line-by-Line Comparison ===\n');
    for (int i = 0; i < maxLen; i++) {
      final la = i < a.length ? a[i] : null;
      final lb = i < b.length ? b[i] : null;
      if (la == lb) {
        sb.writeln('  ${i + 1}: $la');
      } else {
        if (la != null) sb.writeln('- ${i + 1}: $la');
        if (lb != null) sb.writeln('+ ${i + 1}: $lb');
      }
    }
    setState(() => _diffOut = sb.toString());
  }

  void _transformText(String mode) {
    final lines = _textA.text.split('\n');
    String out;
    switch (mode) {
      case 'sort':
        lines.sort();
        out = lines.join('\n');
        break;
      case 'dedup':
        out = lines.toSet().join('\n');
        break;
      case 'upper':
        out = _textA.text.toUpperCase();
        break;
      case 'lower':
        out = _textA.text.toLowerCase();
        break;
      default:
        out = 'Lines: ${lines.length} | Words: ${_textA.text.trim().split(RegExp(r'\s+')).length} | Chars: ${_textA.text.length}';
    }
    setState(() => _diffOut = out);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final pal = widget.palette;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SectionBanner(
            title: s.tabUtilities,
            subtitle: s.t(
              'حاسبة الشبكات CIDR واختبار RTT، محولات الأنظمة العددية والزمن، مولد UUID، ومقارن النصوص',
              'IPv4 CIDR & RTT Benchmark, Radix/Epoch Converters, UUID Batch Generator & Diff Engine',
            ),
            icon: Icons.calculate_outlined,
            palette: pal,
          ),
        ),
        TabBar(
          controller: _tabs,
          indicatorColor: pal.accent,
          labelColor: pal.accent,
          tabs: [
            Tab(text: s.t('الشبكات و CIDR', 'Network & CIDR')),
            Tab(text: s.t('المحولات و UUID', 'Converters & UUID')),
            Tab(text: s.t('المقارنة والنصوص', 'Diff & Text Ops')),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(controller: _cidrCtrl, decoration: const InputDecoration(labelText: 'IPv4 / CIDR (e.g. 10.0.0.1/22)', isDense: true)),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => setState(() => _netOut = CyberEngine.calculateSubnet(_cidrCtrl.text)),
                          child: Text(s.t('حساب', 'Calculate')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(controller: _pingHostCtrl, decoration: const InputDecoration(labelText: 'TCP Ping Host', isDense: true)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(controller: _pingPortCtrl, decoration: const InputDecoration(labelText: 'Port', isDense: true)),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  final port = int.tryParse(_pingPortCtrl.text.trim()) ?? 443;
                                  final out = await CyberEngine.tcpPingBenchmark(_pingHostCtrl.text.trim(), port);
                                  if (mounted) {
                                    setState(() {
                                      _netOut = out;
                                      _busy = false;
                                    });
                                  }
                                },
                          child: const Text('RTT Ping'),
                        ),
                      ],
                    ),
                  ),
                  if (_busy) ...[const SizedBox(height: 8), LinearProgressIndicator(color: pal.accent)],
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12), border: Border.all(color: pal.border)),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: SelectableText(_netOut, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    ),
                  ),
                ],
              ),
              ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        Expanded(child: TextField(controller: _numInputCtrl, decoration: const InputDecoration(labelText: 'Integer / 0xHex / 0bBin', isDense: true))),
                        const SizedBox(width: 8),
                        FilledButton(onPressed: _convertBase, child: const Text('Convert Radix')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        Expanded(child: TextField(controller: _epochCtrl, decoration: const InputDecoration(labelText: 'Unix Epoch (seconds)', isDense: true))),
                        const SizedBox(width: 8),
                        OutlinedButton(onPressed: _convertEpoch, child: const Text('Decode Epoch')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(onPressed: _generateUuids, child: const Text('Generate 10x UUID v4')),
                    ],
                  ),
                  if (_convOut.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12), border: Border.all(color: pal.border)),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: SelectableText(_convOut, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                      ),
                    ),
                  ],
                ],
              ),
              ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: TextField(controller: _textA, maxLines: 4, style: const TextStyle(fontFamily: 'monospace', fontSize: 12), decoration: const InputDecoration(labelText: 'Source Text A')),
                  ),
                  const SizedBox(height: 8),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: TextField(controller: _textB, maxLines: 4, style: const TextStyle(fontFamily: 'monospace', fontSize: 12), decoration: const InputDecoration(labelText: 'Target Text B (for Diff)')),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      FilledButton(onPressed: _computeDiff, child: const Text('Compare Diff')),
                      OutlinedButton(onPressed: () => _transformText('sort'), child: const Text('Sort Lines')),
                      OutlinedButton(onPressed: () => _transformText('dedup'), child: const Text('Deduplicate')),
                      OutlinedButton(onPressed: () => _transformText('upper'), child: const Text('UPPER')),
                      OutlinedButton(onPressed: () => _transformText('lower'), child: const Text('lower')),
                      OutlinedButton(onPressed: () => _transformText('stats'), child: const Text('Metrics')),
                    ],
                  ),
                  if (_diffOut.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12), border: Border.all(color: pal.border)),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: SelectableText(_diffOut, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
