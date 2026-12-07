import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import '../models/shell_config.dart';
import 'shell_service.dart';

class CyberEngine {
  static const Map<String, String> _ouiVendors = {
    '00:50:56': 'VMware',
    '00:0C:29': 'VMware',
    '08:00:27': 'Oracle VirtualBox',
    '52:54:00': 'QEMU/KVM',
    'B8:27:EB': 'Raspberry Pi Foundation',
    'DC:A6:32': 'Raspberry Pi Trading',
    'E4:5F:01': 'Raspberry Pi Trading',
    '24:0A:C4': 'Espressif Systems',
    '30:AE:A4': 'Espressif Systems',
    'AC:67:B2': 'Espressif Systems',
    'D8:BF:C0': 'Espressif Systems',
    'F0:9F:C2': 'Ubiquiti Networks',
    '74:83:C2': 'Ubiquiti Networks',
    '18:E8:29': 'Ubiquiti Networks',
    '4C:5E:0C': 'MikroTik',
    'D4:CA:6D': 'MikroTik',
    'CC:2D:E0': 'MikroTik',
    '50:C7:BF': 'TP-Link Technologies',
    'C0:25:E9': 'TP-Link Technologies',
    'EC:08:6B': 'TP-Link Technologies',
    'A4:2B:B0': 'TP-Link Technologies',
    '14:CC:20': 'TP-Link Technologies',
    '00:1D:0F': 'TP-Link Technologies',
    '00:1B:63': 'Apple Inc.',
    'F4:F5:D8': 'Google LLC',
    '3C:5A:B4': 'Google LLC',
    '28:6C:07': 'Xiaomi Communications',
    '64:09:80': 'Xiaomi Communications',
    '78:11:DC': 'Xiaomi Communications',
    '00:E0:4C': 'Realtek Semiconductor',
    '2C:F0:5D': 'Micro-Star International',
    '1C:1B:0D': 'Gigabyte Technology',
    '04:D4:C4': 'ASUSTek Computer',
    '18:31:BF': 'ASUSTek Computer',
    '28:D2:44': 'Lenovo Group',
    '00:25:90': 'Super Micro Computer',
    '00:15:5D': 'Microsoft Hyper-V',
    '00:1A:79': 'Cisco Systems',
    '00:1E:13': 'Cisco Systems',
    '00:26:0B': 'Cisco Systems',
    'C8:3A:35': 'Tenda Technology',
    'B0:4E:26': 'TP-Link Technologies',
    '70:4F:57': 'TP-Link Technologies',
  };

  static String lookupMacVendor(String mac) {
    final clean = mac.trim().toUpperCase();
    if (clean.length < 8) return 'Unregistered OUI';
    final prefix = clean.substring(0, 8);
    return _ouiVendors[prefix] ?? 'Vendor Prefix ($prefix)';
  }

  static String parseProcNetSockets(String raw, {String proto = 'TCP'}) {
    const states = {
      '01': 'ESTABLISHED',
      '02': 'SYN_SENT',
      '03': 'SYN_RECV',
      '04': 'FIN_WAIT1',
      '05': 'FIN_WAIT2',
      '06': 'TIME_WAIT',
      '07': 'CLOSE',
      '08': 'CLOSE_WAIT',
      '09': 'LAST_ACK',
      '0A': 'LISTEN',
      '0B': 'CLOSING',
    };

    String decodeHexIpPort(String hexPair) {
      final parts = hexPair.split(':');
      if (parts.length != 2) return hexPair;
      final ipHex = parts[0];
      final port = int.tryParse(parts[1], radix: 16) ?? 0;
      if (ipHex.length == 8) {
        final b3 = int.parse(ipHex.substring(0, 2), radix: 16);
        final b2 = int.parse(ipHex.substring(2, 4), radix: 16);
        final b1 = int.parse(ipHex.substring(4, 6), radix: 16);
        final b0 = int.parse(ipHex.substring(6, 8), radix: 16);
        return '$b0.$b1.$b2.$b3:$port';
      }
      return '$ipHex:$port';
    }

    final lines = raw.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (lines.length <= 1) return 'No active $proto sockets visible.';
    final sb = StringBuffer('PROTO  LOCAL_ADDRESS           REMOTE_ADDRESS          STATE        UID\n');
    sb.writeln('--------------------------------------------------------------------------');
    for (final line in lines.skip(1)) {
      final cols = line.split(RegExp(r'\s+'));
      if (cols.length < 8) continue;
      final local = decodeHexIpPort(cols[1]).padRight(22);
      final remote = decodeHexIpPort(cols[2]).padRight(22);
      final st = (states[cols[3].toUpperCase()] ?? cols[3]).padRight(12);
      final uid = cols[7];
      sb.writeln('${proto.padRight(6)} $local  $remote  $st $uid');
    }
    return sb.toString();
  }

  static String calculateSubnet(String cidrInput) {
    final clean = cidrInput.trim();
    final parts = clean.split('/');
    final ipStr = parts[0].trim();
    final prefix = parts.length > 1 ? (int.tryParse(parts[1].trim()) ?? 24).clamp(0, 32) : 24;
    final octets = ipStr.split('.').map(int.tryParse).toList();
    if (octets.length != 4 || octets.any((o) => o == null || o < 0 || o > 255)) {
      return 'Invalid IPv4 CIDR specification. Expected format: 192.168.1.0/24';
    }

    final ipInt = ((octets[0]! << 24) | (octets[1]! << 16) | (octets[2]! << 8) | octets[3]!) & 0xFFFFFFFF;
    final maskInt = prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    final wildcardInt = (~maskInt) & 0xFFFFFFFF;
    final networkInt = ipInt & maskInt;
    final broadcastInt = networkInt | wildcardInt;

    String fmtIp(int v) =>
        '${(v >> 24) & 0xFF}.${(v >> 16) & 0xFF}.${(v >> 8) & 0xFF}.${v & 0xFF}';
    String fmtBin(int v) => [
          ((v >> 24) & 0xFF).toRadixString(2).padLeft(8, '0'),
          ((v >> 16) & 0xFF).toRadixString(2).padLeft(8, '0'),
          ((v >> 8) & 0xFF).toRadixString(2).padLeft(8, '0'),
          (v & 0xFF).toRadixString(2).padLeft(8, '0'),
        ].join('.');

    final totalAddrs = pow(2, 32 - prefix).toInt();
    final usable = prefix >= 31 ? (prefix == 32 ? 1 : 2) : (totalAddrs - 2);
    final firstUsable = prefix >= 31 ? networkInt : networkInt + 1;
    final lastUsable = prefix >= 31 ? broadcastInt : broadcastInt - 1;

    final firstOctet = octets[0]!;
    final secondOctet = octets[1]!;
    final isPrivate = firstOctet == 10 ||
        (firstOctet == 172 && secondOctet >= 16 && secondOctet <= 31) ||
        (firstOctet == 192 && secondOctet == 168);
    final ipScope = firstOctet == 127
        ? 'Loopback'
        : (isPrivate ? 'RFC 1918 Private' : (firstOctet >= 224 ? 'Multicast / Reserved' : 'Public Routable'));

    return '''
=== IPv4 CIDR & Subnet Specification ===
Input CIDR:        ${fmtIp(ipInt)}/$prefix
Network Address:   ${fmtIp(networkInt)}
Broadcast Address: ${fmtIp(broadcastInt)}
Subnet Mask:       ${fmtIp(maskInt)}
Wildcard Mask:     ${fmtIp(wildcardInt)}
Usable Host Range: ${fmtIp(firstUsable)} - ${fmtIp(lastUsable)}
Total Addresses:   $totalAddrs
Usable Hosts:      $usable
Address Scope:     $ipScope
Binary Address:    ${fmtBin(ipInt)}
Binary Netmask:    ${fmtBin(maskInt)}
''';
  }

  static Future<String> tcpPingBenchmark(String host, int port, {int count = 5}) async {
    final samples = <int>[];
    int failures = 0;
    final sb = StringBuffer('=== TCP Latency Benchmark: $host:$port ($count probes) ===\n');
    for (int i = 1; i <= count; i++) {
      final sw = Stopwatch()..start();
      try {
        final s = await Socket.connect(host, port, timeout: const Duration(seconds: 3));
        sw.stop();
        s.destroy();
        samples.add(sw.elapsedMilliseconds);
        sb.writeln('Probe #$i: connected in ${sw.elapsedMilliseconds} ms');
      } catch (e) {
        sw.stop();
        failures++;
        sb.writeln('Probe #$i: failed ($e)');
      }
    }
    if (samples.isNotEmpty) {
      final minMs = samples.reduce(min);
      final maxMs = samples.reduce(max);
      final avgMs = samples.reduce((a, b) => a + b) / samples.length;
      sb.writeln('\nSummary: ${samples.length}/$count succeeded (${(failures * 100 / count).toStringAsFixed(0)}% loss)');
      sb.writeln('RTT Min: $minMs ms | Avg: ${avgMs.toStringAsFixed(2)} ms | Max: $maxMs ms');
    } else {
      sb.writeln('\nSummary: 100% connection failure on $host:$port.');
    }
    return sb.toString();
  }

  static Future<String> discoverLan({
    required ShellConfig shellConfig,
    required String projectDir,
    bool deepSweep = true,
  }) async {
    final buf = StringBuffer();
    final subnets = <String>{};

    buf.writeln('=== 1. Network Interfaces ===');
    try {
      final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          buf.writeln('- ${iface.name}: ${addr.address} ${addr.isLoopback ? "(loopback)" : ""}');
          final parts = addr.address.split('.');
          if (parts.length == 4 && !addr.isLoopback) {
            subnets.add('${parts[0]}.${parts[1]}.${parts[2]}');
          }
        }
      }
    } catch (e) {
      buf.writeln('Interface enumeration note: $e');
    }

    buf.writeln('\n=== 2. Routing & DNS Configuration ===');
    final routeRes = await ShellService.exec(
      command: 'ip route 2>/dev/null; getprop net.dns1 2>/dev/null; getprop net.dns2 2>/dev/null',
      workingDir: projectDir,
      config: shellConfig,
      timeoutSec: 15,
    );
    buf.writeln(routeRes.combinedOutput.isEmpty ? '(Restricted in current execution mode)' : routeRes.combinedOutput);

    buf.writeln('\n=== 3. ARP / Neighbor Table & OUI Identification ===');
    final arpRes = await ShellService.exec(
      command: 'cat /proc/net/arp 2>/dev/null || ip neigh 2>/dev/null',
      workingDir: projectDir,
      config: shellConfig,
      timeoutSec: 15,
    );
    if (arpRes.combinedOutput.isNotEmpty) {
      for (final line in arpRes.combinedOutput.split('\n')) {
        final macMatch = RegExp(r'([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}').firstMatch(line);
        if (macMatch != null) {
          final mac = macMatch.group(0)!;
          if (mac != '00:00:00:00:00:00') {
            buf.writeln('$line  -> [${lookupMacVendor(mac)}]');
          } else {
            buf.writeln(line);
          }
        } else {
          buf.writeln(line);
        }
      }
    } else {
      buf.writeln('(ARP table restricted on this Android SDK without Root)');
    }

    if (shellConfig.isRootMode) {
      buf.writeln('\n=== 4. Privileged Socket Inspection (Root) ===');
      final rootRes = await ShellService.exec(
        command: 'ss -tunap 2>/dev/null || netstat -tunap 2>/dev/null || cat /proc/net/tcp 2>/dev/null | head -n 40',
        workingDir: projectDir,
        config: shellConfig,
        timeoutSec: 15,
      );
      buf.writeln(rootRes.combinedOutput.isEmpty ? '(No active socket data)' : rootRes.combinedOutput);
    }

    if (deepSweep && subnets.isNotEmpty) {
      final subnet = subnets.first;
      buf.writeln('\n=== 5. Active LAN Host Sweep ($subnet.1-254) ===');
      final activeHosts = <String>[];
      const probePorts = [80, 443, 22, 445, 139, 8080, 5555, 53, 3389];

      for (int batchStart = 1; batchStart <= 254; batchStart += 32) {
        final batchEnd = (batchStart + 31).clamp(1, 254);
        await Future.wait(
          List.generate(batchEnd - batchStart + 1, (idx) async {
            final ip = '$subnet.${batchStart + idx}';
            for (final port in probePorts) {
              try {
                final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 260));
                s.destroy();
                activeHosts.add('- $ip  (responsive on $port/tcp)');
                break;
              } catch (_) {}
            }
          }),
        );
      }
      buf.writeln(activeHosts.isEmpty
          ? 'No hosts responded on standard TCP probe ports.'
          : activeHosts.join('\n'));
    }

    return buf.toString();
  }

  static List<int> parsePortSpec(String spec) {
    final ports = <int>{};
    for (final token in spec.split(',')) {
      final t = token.trim();
      if (t.isEmpty) continue;
      if (t.contains('-')) {
        final parts = t.split('-');
        final start = int.tryParse(parts[0].trim()) ?? 0;
        final end = int.tryParse(parts[1].trim()) ?? 0;
        for (int port = start; port <= end && ports.length < 2048; port++) {
          if (port > 0 && port <= 65535) ports.add(port);
        }
      } else {
        final port = int.tryParse(t);
        if (port != null && port > 0 && port <= 65535) ports.add(port);
      }
    }
    final list = ports.toList()..sort();
    return list;
  }

  static const Map<int, String> commonServices = {
    21: 'FTP',
    22: 'SSH',
    23: 'Telnet',
    25: 'SMTP',
    53: 'DNS',
    80: 'HTTP',
    110: 'POP3',
    111: 'RPCBind',
    135: 'MSRPC',
    139: 'NetBIOS',
    143: 'IMAP',
    443: 'HTTPS',
    445: 'SMB',
    465: 'SMTPS',
    554: 'RTSP',
    587: 'Submission',
    993: 'IMAPS',
    995: 'POP3S',
    1433: 'MSSQL',
    1521: 'Oracle',
    1883: 'MQTT',
    2049: 'NFS',
    2375: 'Docker',
    3000: 'Node/Dev',
    3306: 'MySQL',
    3389: 'RDP',
    5000: 'Flask/UPnP',
    5432: 'PostgreSQL',
    5555: 'Android ADB',
    5900: 'VNC',
    6379: 'Redis',
    8000: 'HTTP-Alt',
    8080: 'HTTP-Proxy',
    8443: 'HTTPS-Alt',
    8888: 'Jupyter/Alt',
    9000: 'PHP-FPM/Sonar',
    9200: 'Elasticsearch',
    27017: 'MongoDB',
  };

  static Future<String> scanPorts({
    required String host,
    required List<int> ports,
    bool grabBanner = true,
  }) async {
    final sw = Stopwatch()..start();
    final openResults = <String>[];

    for (int i = 0; i < ports.length; i += 64) {
      final batch = ports.sublist(i, (i + 64).clamp(0, ports.length));
      await Future.wait(batch.map((port) async {
        try {
          final socket = await Socket.connect(host, port, timeout: const Duration(milliseconds: 850));
          String banner = '';
          if (grabBanner) {
            try {
              if (port == 80 || port == 8080 || port == 8000 || port == 8888) {
                socket.write('HEAD / HTTP/1.0\r\nHost: $host\r\n\r\n');
              } else {
                socket.write('\r\n');
              }
              await socket.flush();
              final chunk = await socket.first.timeout(const Duration(milliseconds: 550));
              banner = utf8
                  .decode(chunk, allowMalformed: true)
                  .replaceAll(RegExp(r'[\r\n]+'), ' | ')
                  .trim();
              if (banner.length > 100) banner = '${banner.substring(0, 100)}...';
            } catch (_) {}
          }
          socket.destroy();
          final svc = commonServices[port] ?? 'unassigned';
          openResults.add('${port.toString().padRight(6)} OPEN   [${svc.padRight(12)}] ${banner.isNotEmpty ? "-> $banner" : ""}');
        } catch (_) {}
      }));
    }

    sw.stop();
    openResults.sort();
    final buf = StringBuffer()
      ..writeln('=== Port & Service Enumeration Report: $host ===')
      ..writeln('Evaluated ${ports.length} TCP ports in ${sw.elapsedMilliseconds} ms\n');
    if (openResults.isEmpty) {
      buf.writeln('No open TCP ports detected within specified scope.');
    } else {
      buf.writeln('PORT   STATE  SERVICE        BANNER');
      buf.writeln('------------------------------------------------------------');
      for (final r in openResults) {
        buf.writeln(r);
      }
    }
    return buf.toString();
  }

  static Future<String> dnsLookup(String domain) async {
    final clean = domain.trim().replaceFirst(RegExp(r'^https?://'), '').split('/').first.split(':').first;
    final buf = StringBuffer()..writeln('=== DNS Intelligence Report: $clean ===');

    try {
      final local = await InternetAddress.lookup(clean);
      buf.writeln('System Resolver IPs: ${local.map((a) => a.address).join(", ")}');
    } catch (e) {
      buf.writeln('System Resolver Note: $e');
    }

    const recordTypes = ['A', 'AAAA', 'MX', 'TXT', 'NS', 'CNAME', 'SOA', 'CAA'];
    for (final rType in recordTypes) {
      try {
        final uri = Uri.parse('https://cloudflare-dns.com/dns-query?name=$clean&type=$rType');
        final resp = await http.get(uri, headers: {'Accept': 'application/dns-json'}).timeout(const Duration(seconds: 8));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final answers = data['Answer'] as List<dynamic>? ?? [];
          if (answers.isNotEmpty) {
            buf.writeln('\n[$rType Records]');
            for (final a in answers) {
              final m = a as Map<String, dynamic>;
              buf.writeln('  ${m['name']}  TTL=${m['TTL']}  ${m['data']}');
            }
          }
        }
      } catch (_) {}
    }

    // DMARC & DKIM checks
    try {
      final dmarcUri = Uri.parse('https://cloudflare-dns.com/dns-query?name=_dmarc.$clean&type=TXT');
      final resp = await http.get(dmarcUri, headers: {'Accept': 'application/dns-json'}).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final answers = data['Answer'] as List<dynamic>? ?? [];
        buf.writeln('\n[Email Authentication - DMARC]');
        if (answers.isEmpty) {
          buf.writeln('  [WARN] No _dmarc TXT record published.');
        } else {
          for (final a in answers) {
            buf.writeln('  ${(a as Map<String, dynamic>)['data']}');
          }
        }
      }
    } catch (_) {}

    return buf.toString();
  }

  static Future<String> rdapWhoisLookup(String target) async {
    final clean = target.trim().replaceFirst(RegExp(r'^https?://'), '').split('/').first.split(':').first;
    final buf = StringBuffer()..writeln('=== WHOIS / RDAP & ASN Intelligence: $clean ===');
    final isIp = InternetAddress.tryParse(clean) != null;

    String resolvedIp = clean;
    if (!isIp) {
      try {
        final addrs = await InternetAddress.lookup(clean);
        if (addrs.isNotEmpty) resolvedIp = addrs.first.address;
      } catch (_) {}
    }

    if (InternetAddress.tryParse(resolvedIp) != null) {
      try {
        final geoResp = await http.get(Uri.parse('https://ipwho.is/$resolvedIp')).timeout(const Duration(seconds: 10));
        if (geoResp.statusCode == 200) {
          final g = jsonDecode(geoResp.body) as Map<String, dynamic>;
          if (g['success'] == true) {
            final conn = g['connection'] as Map<String, dynamic>? ?? {};
            buf
              ..writeln('\n--- Geolocation & Autonomous System ---')
              ..writeln('IP: ${g['ip']} (${g['type']})')
              ..writeln('Jurisdiction: ${g['country']} (${g['country_code']}) / ${g['city']}')
              ..writeln('ASN: AS${conn['asn']} | Org: ${conn['org']} | ISP: ${conn['isp']}')
              ..writeln('Domain: ${conn['domain']}');
          }
        }
      } catch (e) {
        buf.writeln('GeoIP lookup exception: $e');
      }
    }

    try {
      final rdapUrl = isIp ? 'https://rdap.org/ip/$clean' : 'https://rdap.org/domain/$clean';
      final rdapResp = await http.get(Uri.parse(rdapUrl)).timeout(const Duration(seconds: 12));
      if (rdapResp.statusCode == 200) {
        final data = jsonDecode(rdapResp.body) as Map<String, dynamic>;
        buf.writeln('\n--- RDAP Registry Record ---');
        buf.writeln('Handle: ${data['handle'] ?? 'N/A'}');
        buf.writeln('Entity: ${data['ldhName'] ?? data['name'] ?? clean}');
        final status = (data['status'] as List<dynamic>? ?? []).join(', ');
        if (status.isNotEmpty) buf.writeln('Status: $status');
        final events = data['events'] as List<dynamic>? ?? [];
        for (final ev in events) {
          final em = ev as Map<String, dynamic>;
          buf.writeln('Event (${em['eventAction']}): ${em['eventDate']}');
        }
        final nameservers = data['nameservers'] as List<dynamic>? ?? [];
        if (nameservers.isNotEmpty) {
          buf.writeln('Authoritative Nameservers:');
          for (final ns in nameservers) {
            buf.writeln('  - ${(ns as Map<String, dynamic>)['ldhName']}');
          }
        }
      } else {
        buf.writeln('\nRDAP Registry returned HTTP ${rdapResp.statusCode}');
      }
    } catch (e) {
      buf.writeln('\nRDAP Exception: $e');
    }

    return buf.toString();
  }

  static Future<String> subdomainEnum(String domain) async {
    final clean = domain.trim().replaceFirst(RegExp(r'^https?://'), '').split('/').first.split(':').first;
    final buf = StringBuffer()..writeln('=== Subdomain Enumeration (CT Logs crt.sh): $clean ===');
    try {
      final uri = Uri.parse('https://crt.sh/?q=%25.$clean&output=json');
      final resp = await http.get(uri, headers: {'User-Agent': '101-HUB-IDE/3.0'}).timeout(const Duration(seconds: 25));
      if (resp.statusCode != 200) {
        return '${buf.toString()}\ncrt.sh returned HTTP ${resp.statusCode}';
      }
      final list = jsonDecode(resp.body) as List<dynamic>;
      final subs = <String>{};
      for (final item in list) {
        final nameVal = (item as Map<String, dynamic>)['name_value'] as String? ?? '';
        for (final line in nameVal.split('\n')) {
          final s = line.trim().toLowerCase().replaceFirst('*.', '');
          if (s.endsWith(clean.toLowerCase()) && s.isNotEmpty) {
            subs.add(s);
          }
        }
      }
      final sorted = subs.toList()..sort();
      buf.writeln('Identified ${sorted.length} unique hostnames:\n');
      for (final s in sorted.take(250)) {
        buf.writeln('- $s');
      }
      if (sorted.length > 250) {
        buf.writeln('\n... ${sorted.length - 250} additional entries omitted.');
      }
    } catch (e) {
      buf.writeln('Error querying crt.sh: $e');
    }
    return buf.toString();
  }

  static Future<String> sslAudit(String host, {int port = 443}) async {
    final clean = host.trim().replaceFirst(RegExp(r'^https?://'), '').split('/').first.split(':').first;
    final buf = StringBuffer()..writeln('=== SSL/TLS Certificate & Handshake Audit: $clean:$port ===');
    bool chainTrusted = true;
    try {
      final sec = await SecureSocket.connect(
        clean,
        port,
        timeout: const Duration(seconds: 8),
        onBadCertificate: (_) {
          chainTrusted = false;
          return true;
        },
      );
      final cert = sec.peerCertificate;
      buf.writeln('Chain Verification: ${chainTrusted ? "[PASS] TRUSTED" : "[FAIL] UNTRUSTED / SELF-SIGNED / EXPIRED"}');
      buf.writeln('ALPN Protocol:      ${sec.selectedProtocol ?? "none"}');
      if (cert != null) {
        final daysLeft = cert.endValidity.difference(DateTime.now()).inDays;
        buf.writeln('Subject:            ${cert.subject}');
        buf.writeln('Issuer:             ${cert.issuer}');
        buf.writeln('Valid From (UTC):   ${cert.startValidity.toIso8601String()}');
        buf.writeln('Valid Until (UTC):  ${cert.endValidity.toIso8601String()} ($daysLeft days remaining)');
        buf.writeln('SHA-1 Fingerprint:  ${cert.sha1.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':')}');
        if (daysLeft < 0) {
          buf.writeln('[CRITICAL] Certificate has expired.');
        } else if (daysLeft < 30) {
          buf.writeln('[WARN] Certificate renewal imminent (< 30 days remaining).');
        }
      } else {
        buf.writeln('No peer certificate presented.');
      }
      sec.destroy();
    } catch (e) {
      buf.writeln('TLS Connection Error: $e');
    }
    return buf.toString();
  }

  static Future<String> httpSecurityAudit(String target) async {
    final url = target.trim().startsWith('http') ? target.trim() : 'https://${target.trim()}';
    final uri = Uri.parse(url);
    final buf = StringBuffer()..writeln('=== Web Application & HTTP Security Audit: $uri ===');

    try {
      final sw = Stopwatch()..start();
      final resp = await http.get(uri, headers: {'User-Agent': '101-HUB-IDE/3.0'}).timeout(const Duration(seconds: 20));
      sw.stop();

      buf.writeln('HTTP Status: ${resp.statusCode} (${sw.elapsedMilliseconds} ms)');
      buf.writeln('Payload Size: ${resp.bodyBytes.length} bytes');

      const expectedHeaders = {
        'strict-transport-security': 'HSTS Enforcement',
        'content-security-policy': 'Content Security Policy (XSS Mitigation)',
        'x-frame-options': 'Frame Embedding Protection',
        'x-content-type-options': 'MIME Sniffing Protection',
        'referrer-policy': 'Referrer Header Control',
        'permissions-policy': 'Browser API Capability Policy',
        'cross-origin-opener-policy': 'COOP Isolation',
      };

      int score = 0;
      buf.writeln('\n--- Security Headers Assessment ---');
      expectedHeaders.forEach((h, desc) {
        final val = resp.headers[h];
        if (val != null && val.isNotEmpty) {
          score++;
          buf.writeln('[PASS] $h: $val');
        } else {
          buf.writeln('[MISS] $h ($desc)');
        }
      });
      buf.writeln('Compliance Score: $score / ${expectedHeaders.length}');

      buf.writeln('\n--- Server Fingerprinting & CORS ---');
      buf.writeln('Server Header: ${resp.headers['server'] ?? '(suppressed)'}');
      buf.writeln('X-Powered-By:  ${resp.headers['x-powered-by'] ?? '(suppressed)'}');
      buf.writeln('ACAO Policy:   ${resp.headers['access-control-allow-origin'] ?? '(none)'}');
      final setCookie = resp.headers['set-cookie'];
      if (setCookie != null) {
        buf.writeln('Set-Cookie:    $setCookie');
        if (!setCookie.toLowerCase().contains('httponly')) buf.writeln('  [WARN] Cookie lacks HttpOnly flag');
        if (!setCookie.toLowerCase().contains('secure')) buf.writeln('  [WARN] Cookie lacks Secure flag');
        if (!setCookie.toLowerCase().contains('samesite')) buf.writeln('  [WARN] Cookie lacks SameSite attribute');
      }

      try {
        final req = http.Request('OPTIONS', uri);
        final streamed = await req.send().timeout(const Duration(seconds: 6));
        final allow = streamed.headers['allow'];
        if (allow != null) buf.writeln('Permitted Methods (OPTIONS): $allow');
      } catch (_) {}

      final body = utf8.decode(resp.bodyBytes, allowMalformed: true);
      final title = RegExp(r'<title[^>]*>(.*?)</title>', caseSensitive: false, dotAll: true)
              .firstMatch(body)
              ?.group(1)
              ?.trim() ??
          '';
      final forms = RegExp(r'<form\b[^>]*>', caseSensitive: false).allMatches(body).length;
      final inputs = RegExp(r'<input\b[^>]*>', caseSensitive: false).allMatches(body).length;
      final hiddenInputs = RegExp(r'type=["\x27]?hidden["\x27]?', caseSensitive: false).allMatches(body).length;
      final scripts = RegExp(r'<script[^>]+src=["\x27]([^"\x27]+)', caseSensitive: false)
          .allMatches(body)
          .map((m) => m.group(1) ?? '')
          .toSet()
          .take(25)
          .toList();
      final endpoints = RegExp(r'["\x27](/api/[a-zA-Z0-9_/\-?=&]+)["\x27]')
          .allMatches(body)
          .map((m) => m.group(1) ?? '')
          .toSet()
          .take(25)
          .toList();

      buf.writeln('\n--- Attack Surface Telemetry ---');
      if (title.isNotEmpty) buf.writeln('Document Title: $title');
      buf.writeln('Forms: $forms | Inputs: $inputs (Hidden: $hiddenInputs)');
      if (scripts.isNotEmpty) {
        buf.writeln('External Script Dependencies (${scripts.length}):');
        for (final sc in scripts) {
          buf.writeln('  - $sc');
        }
      }
      if (endpoints.isNotEmpty) {
        buf.writeln('Extracted API Endpoints:');
        for (final ep in endpoints) {
          buf.writeln('  - $ep');
        }
      }

      final secretAlerts = scanTextForSecrets(body);
      if (secretAlerts.isNotEmpty) {
        buf.writeln('\n--- Credential & Secret Exposure Alerts ---');
        for (final a in secretAlerts) {
          buf.writeln('  [ALERT] $a');
        }
      }
    } catch (e) {
      buf.writeln('HTTP Audit Exception: $e');
    }

    return buf.toString();
  }

  static const List<String> defaultDirWordlist = [
    '.env',
    '.env.production',
    '.env.local',
    '.git/HEAD',
    '.git/config',
    '.gitignore',
    '.htaccess',
    '.well-known/security.txt',
    '.well-known/openid-configuration',
    'robots.txt',
    'sitemap.xml',
    'admin',
    'admin/login',
    'administrator',
    'login',
    'dashboard',
    'api',
    'api/v1',
    'api/v2',
    'api/health',
    'health',
    'swagger.json',
    'swagger-ui.html',
    'openapi.json',
    'graphql',
    'config.json',
    'config.php',
    'phpinfo.php',
    'wp-login.php',
    'wp-json/wp/v2/users',
    'backup.zip',
    'backup.tar.gz',
    'db.sql',
    'dump.sql',
    'server-status',
    'metrics',
    'actuator/health',
    'actuator/env',
    'debug',
    'console',
    'uploads',
    'assets',
  ];

  static Future<String> dirFuzz(String baseUrl, {List<String>? customPaths}) async {
    var root = baseUrl.trim();
    if (!root.startsWith('http://') && !root.startsWith('https://')) {
      root = 'https://$root';
    }
    root = root.replaceAll(RegExp(r'/+$'), '');
    final paths = customPaths ?? defaultDirWordlist;
    final found = <String>[];

    int? baselineLen;
    int? baselineStatus;
    try {
      final probeResp = await http
          .get(Uri.parse('$root/__101hub_nonexistent_probe_99412__'))
          .timeout(const Duration(seconds: 6));
      baselineStatus = probeResp.statusCode;
      baselineLen = probeResp.bodyBytes.length;
    } catch (_) {}

    for (int i = 0; i < paths.length; i += 8) {
      final batch = paths.sublist(i, (i + 8).clamp(0, paths.length));
      await Future.wait(batch.map((path) async {
        final cleanPath = path.trim().replaceFirst(RegExp(r'^/+'), '');
        if (cleanPath.isEmpty) return;
        try {
          final client = http.Client();
          try {
            final req = http.Request('GET', Uri.parse('$root/$cleanPath'))
              ..followRedirects = false
              ..headers['User-Agent'] = '101-HUB-IDE/3.0';
            final streamed = await client.send(req).timeout(const Duration(seconds: 6));
            final bytes = await streamed.stream.toBytes();
            final st = streamed.statusCode;
            final isWildcardDup = baselineStatus == 200 && st == 200 && (bytes.length - (baselineLen ?? 0)).abs() < 40;
            if ((st < 400 || st == 401 || st == 403) && !isWildcardDup) {
              found.add('[$st] /$cleanPath (${bytes.length} bytes)');
            }
          } finally {
            client.close();
          }
        } catch (_) {}
      }));
    }

    final buf = StringBuffer()
      ..writeln('=== Sensitive Path & Directory Enumeration: $root ===')
      ..writeln('Probed ${paths.length} endpoints:\n');
    if (found.isEmpty) {
      buf.writeln('No exposed endpoints or configuration artifacts detected.');
    } else {
      for (final f in found) {
        buf.writeln('- $f');
      }
    }
    return buf.toString();
  }

  static int _crc32(List<int> bytes) {
    int crc = 0xFFFFFFFF;
    for (final b in bytes) {
      crc ^= b;
      for (int i = 0; i < 8; i++) {
        crc = (crc & 1) != 0 ? ((crc >> 1) ^ 0xEDB88320) : (crc >> 1);
      }
    }
    return crc ^ 0xFFFFFFFF;
  }

  static int _fnv1a32(List<int> bytes) {
    int hash = 0x811c9dc5;
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  static String _base32Encode(List<int> bytes) {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    final out = StringBuffer();
    int buffer = 0;
    int bitsLeft = 0;
    for (final b in bytes) {
      buffer = (buffer << 8) | (b & 0xFF);
      bitsLeft += 8;
      while (bitsLeft >= 5) {
        bitsLeft -= 5;
        out.write(alphabet[(buffer >> bitsLeft) & 0x1F]);
      }
    }
    if (bitsLeft > 0) {
      out.write(alphabet[(buffer << (5 - bitsLeft)) & 0x1F]);
    }
    while (out.length % 8 != 0) {
      out.write('=');
    }
    return out.toString();
  }

  static String _base32Decode(String input) {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    final clean = input.toUpperCase().replaceAll('=', '').replaceAll(RegExp(r'\s+'), '');
    int buffer = 0;
    int bitsLeft = 0;
    final out = <int>[];
    for (int i = 0; i < clean.length; i++) {
      final val = alphabet.indexOf(clean[i]);
      if (val < 0) continue;
      buffer = (buffer << 5) | val;
      bitsLeft += 5;
      if (bitsLeft >= 8) {
        bitsLeft -= 8;
        out.add((buffer >> bitsLeft) & 0xFF);
      }
    }
    return utf8.decode(out, allowMalformed: true);
  }

  static String _rot47(String text) {
    return String.fromCharCodes(text.codeUnits.map((c) {
      if (c >= 33 && c <= 126) return 33 + ((c - 33 + 47) % 94);
      return c;
    }));
  }

  static String _atbash(String text) {
    return String.fromCharCodes(text.codeUnits.map((c) {
      if (c >= 65 && c <= 90) return 90 - (c - 65);
      if (c >= 97 && c <= 122) return 122 - (c - 97);
      return c;
    }));
  }

  static String _vigenere(String text, String key, {required bool decrypt}) {
    final cleanKey = key.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
    if (cleanKey.isEmpty) return 'Specify alphabetic key for Vigenere operation.';
    final out = <int>[];
    int ki = 0;
    for (final c in text.codeUnits) {
      if (c >= 65 && c <= 90) {
        final shift = cleanKey.codeUnitAt(ki % cleanKey.length) - 65;
        final delta = decrypt ? (26 - shift) : shift;
        out.add(((c - 65 + delta) % 26) + 65);
        ki++;
      } else if (c >= 97 && c <= 122) {
        final shift = cleanKey.codeUnitAt(ki % cleanKey.length) - 65;
        final delta = decrypt ? (26 - shift) : shift;
        out.add(((c - 97 + delta) % 26) + 97);
        ki++;
      } else {
        out.add(c);
      }
    }
    return String.fromCharCodes(out);
  }

  static List<int> _rc4(List<int> data, List<int> key) {
    final s = List<int>.generate(256, (i) => i);
    int j = 0;
    for (int i = 0; i < 256; i++) {
      j = (j + s[i] + key[i % key.length]) & 0xFF;
      final tmp = s[i];
      s[i] = s[j];
      s[j] = tmp;
    }
    int i = 0;
    j = 0;
    final out = <int>[];
    for (final b in data) {
      i = (i + 1) & 0xFF;
      j = (j + s[i]) & 0xFF;
      final tmp = s[i];
      s[i] = s[j];
      s[j] = tmp;
      out.add(b ^ s[(s[i] + s[j]) & 0xFF]);
    }
    return out;
  }

  static String cryptoLab(String operation, String input, {String key = ''}) {
    final bytes = utf8.encode(input);
    switch (operation) {
      case 'md5':
        return 'MD5:\n${md5.convert(bytes)}';
      case 'sha1':
        return 'SHA-1:\n${sha1.convert(bytes)}';
      case 'sha224':
        return 'SHA-224:\n${sha224.convert(bytes)}';
      case 'sha256':
        return 'SHA-256:\n${sha256.convert(bytes)}';
      case 'sha384':
        return 'SHA-384:\n${sha384.convert(bytes)}';
      case 'sha512':
        return 'SHA-512:\n${sha512.convert(bytes)}';
      case 'crc32':
        return 'CRC32 (IEEE 802.3):\n0x${_crc32(bytes).toRadixString(16).padLeft(8, '0').toUpperCase()}';
      case 'fnv1a':
        return 'FNV-1a (32-bit):\n0x${_fnv1a32(bytes).toRadixString(16).padLeft(8, '0').toUpperCase()}';
      case 'hmac_sha256':
        return 'HMAC-SHA256:\n${Hmac(sha256, utf8.encode(key)).convert(bytes)}';
      case 'hmac_sha512':
        return 'HMAC-SHA512:\n${Hmac(sha512, utf8.encode(key)).convert(bytes)}';
      case 'b64_enc':
        return 'Base64 Encode:\n${base64Encode(bytes)}';
      case 'b64_dec':
        return 'Base64 Decode:\n${utf8.decode(base64Decode(input.trim()), allowMalformed: true)}';
      case 'b64url_enc':
        return 'Base64URL Encode:\n${base64UrlEncode(bytes).replaceAll('=', '')}';
      case 'b32_enc':
        return 'Base32 Encode (RFC 4648):\n${_base32Encode(bytes)}';
      case 'b32_dec':
        return 'Base32 Decode:\n${_base32Decode(input)}';
      case 'hex_enc':
        return 'Hexadecimal Encode:\n${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}';
      case 'hex_dec':
        final cleanHex = input.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
        final out = <int>[];
        for (int i = 0; i + 1 < cleanHex.length; i += 2) {
          out.add(int.parse(cleanHex.substring(i, i + 2), radix: 16));
        }
        return 'Hexadecimal Decode:\n${utf8.decode(out, allowMalformed: true)}';
      case 'bin_enc':
        return 'Binary (8-bit):\n${bytes.map((b) => b.toRadixString(2).padLeft(8, '0')).join(' ')}';
      case 'bin_dec':
        final bins = input.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
        final decoded = bins.map((b) => int.parse(b, radix: 2)).toList();
        return 'Binary Decode:\n${utf8.decode(decoded, allowMalformed: true)}';
      case 'url_enc':
        return 'URL Encode:\n${Uri.encodeComponent(input)}';
      case 'url_dec':
        return 'URL Decode:\n${Uri.decodeComponent(input)}';
      case 'rot13':
        return 'ROT13:\n${_caesar(input, 13)}';
      case 'rot47':
        return 'ROT47:\n${_rot47(input)}';
      case 'atbash':
        return 'Atbash Cipher:\n${_atbash(input)}';
      case 'vigenere_enc':
        return 'Vigenere Encrypt:\n${_vigenere(input, key, decrypt: false)}';
      case 'vigenere_dec':
        return 'Vigenere Decrypt:\n${_vigenere(input, key, decrypt: true)}';
      case 'caesar_all':
        final sb = StringBuffer('Caesar Exhaustive Search (Shifts 1..25):\n');
        for (int s = 1; s <= 25; s++) {
          sb.writeln('${s.toString().padLeft(2, '0')}: ${_caesar(input, s)}');
        }
        return sb.toString();
      case 'xor':
        if (key.isEmpty) return 'Key parameter required for XOR cipher.';
        final kBytes = utf8.encode(key);
        final res = List<int>.generate(bytes.length, (i) => bytes[i] ^ kBytes[i % kBytes.length]);
        return 'XOR Hex:\n${res.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}\n\nXOR UTF-8:\n${utf8.decode(res, allowMalformed: true)}';
      case 'rc4':
        if (key.isEmpty) return 'Key parameter required for RC4 stream cipher.';
        final res = _rc4(bytes, utf8.encode(key));
        return 'RC4 Output (Hex):\n${res.map((b) => b.toRadixString(16).padLeft(2, '0')).join('')}';
      case 'jwt_decode':
        final parts = input.trim().split('.');
        if (parts.length < 2) return 'Invalid JWT token (expected header.payload.signature).';
        const pretty = JsonEncoder.withIndent('  ');
        final h = jsonDecode(utf8.decode(base64Decode(base64Url.normalize(parts[0]))));
        final p = jsonDecode(utf8.decode(base64Decode(base64Url.normalize(parts[1]))));
        final sb = StringBuffer()
          ..writeln('=== JWT Header ===\n${pretty.convert(h)}')
          ..writeln('\n=== JWT Payload ===\n${pretty.convert(p)}');
        if (h is Map && (h['alg']?.toString().toLowerCase() == 'none')) {
          sb.writeln('\n[CRITICAL] alg=none detected (signature bypass vulnerability).');
        }
        if (p is Map && p['exp'] is num) {
          final expDt = DateTime.fromMillisecondsSinceEpoch((p['exp'] as num).toInt() * 1000, isUtc: true);
          sb.writeln('\nExpiration (UTC): $expDt (${expDt.isBefore(DateTime.now().toUtc()) ? "EXPIRED" : "ACTIVE"})');
        }
        if (key.isNotEmpty && parts.length == 3) {
          final hmac = Hmac(sha256, utf8.encode(key));
          final sig = base64UrlEncode(hmac.convert(utf8.encode('${parts[0]}.${parts[1]}')).bytes).replaceAll('=', '');
          sb.writeln('\nHS256 Signature Verification: ${sig == parts[2] ? "[PASS] VALID SECRET" : "[FAIL] INVALID SECRET"}');
        }
        return sb.toString();
      case 'jwt_sign':
        if (key.isEmpty) return 'Specify secret in Key field to sign HS256 JWT.';
        final headerB64 = base64UrlEncode(utf8.encode('{"alg":"HS256","typ":"JWT"}')).replaceAll('=', '');
        final payloadJson = input.trim().isEmpty ? '{"sub":"101hub","role":"admin"}' : input.trim();
        final payloadB64 = base64UrlEncode(utf8.encode(payloadJson)).replaceAll('=', '');
        final sig = base64UrlEncode(Hmac(sha256, utf8.encode(key)).convert(utf8.encode('$headerB64.$payloadB64')).bytes).replaceAll('=', '');
        return 'Signed JWT (HS256):\n$headerB64.$payloadB64.$sig';
      case 'hash_id':
        final h = input.trim();
        final isHex = RegExp(r'^[0-9a-fA-F]+$').hasMatch(h);
        if (h.startsWith(r'$2a$') || h.startsWith(r'$2b$') || h.startsWith(r'$2y$')) {
          return 'Identified Algorithm: bcrypt (Blowfish KDF)';
        }
        if (h.startsWith(r'$argon2')) return 'Identified Algorithm: Argon2';
        if (h.startsWith(r'$6$')) return 'Identified Algorithm: sha512crypt (UNIX Shadow)';
        if (h.startsWith(r'$5$')) return 'Identified Algorithm: sha256crypt';
        if (h.startsWith(r'$1$')) return 'Identified Algorithm: md5crypt';
        if (!isHex) return 'Non-hexadecimal format (candidate: Base64, JWT, or salted digest). Length=${h.length}';
        switch (h.length) {
          case 8:
            return 'Candidate Algorithms: CRC32 / Adler32 / FNV-1a (32-bit)';
          case 32:
            return 'Candidate Algorithms: MD5, NTLM, MD4, LM (128-bit)';
          case 40:
            return 'Candidate Algorithms: SHA-1, RIPEMD-160, MySQL5 (160-bit)';
          case 56:
            return 'Candidate Algorithms: SHA-224 (224-bit)';
          case 64:
            return 'Candidate Algorithms: SHA-256, SHA3-256, BLAKE2s (256-bit)';
          case 96:
            return 'Candidate Algorithms: SHA-384, SHA3-384 (384-bit)';
          case 128:
            return 'Candidate Algorithms: SHA-512, SHA3-512, Whirlpool (512-bit)';
          default:
            return 'Hexadecimal digest of ${h.length} characters (${h.length * 4} bits)';
        }
      case 'pass_audit':
        int pool = 0;
        if (RegExp(r'[a-z]').hasMatch(input)) pool += 26;
        if (RegExp(r'[A-Z]').hasMatch(input)) pool += 26;
        if (RegExp(r'[0-9]').hasMatch(input)) pool += 10;
        if (RegExp(r'[^a-zA-Z0-9]').hasMatch(input)) pool += 33;
        final entropyBits = pool == 0 ? 0.0 : input.length * (log(pool) / ln2);
        final rating = entropyBits >= 80
            ? 'ENTERPRISE STRONG'
            : (entropyBits >= 55 ? 'MODERATE' : 'WEAK');
        return 'Password Strength Assessment:\nLength: ${input.length} chars\nCharset Pool: $pool\nEstimated Entropy: ${entropyBits.toStringAsFixed(1)} bits\nRating: $rating';
      case 'gen_secret':
        final rnd = Random.secure();
        const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#\$%^&*()-_=+';
        final pass = List.generate(28, (_) => chars[rnd.nextInt(chars.length)]).join();
        final hexKey = List.generate(32, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        final b = List<int>.generate(16, (_) => rnd.nextInt(256));
        b[6] = (b[6] & 0x0F) | 0x40;
        b[8] = (b[8] & 0x3F) | 0x80;
        String hx(int i) => b[i].toRadixString(16).padLeft(2, '0');
        final uuid = '${hx(0)}${hx(1)}${hx(2)}${hx(3)}-${hx(4)}${hx(5)}-${hx(6)}${hx(7)}-${hx(8)}${hx(9)}-${hx(10)}${hx(11)}${hx(12)}${hx(13)}${hx(14)}${hx(15)}';
        return 'Cryptographic Password (28 chars):\n$pass\n\n256-bit Symmetric Hex Key:\n$hexKey\n\nUUID v4:\n$uuid';
      default:
        return 'Unsupported operation: $operation';
    }
  }

  static String _caesar(String text, int shift) {
    return String.fromCharCodes(text.codeUnits.map((c) {
      if (c >= 65 && c <= 90) return ((c - 65 + shift) % 26) + 65;
      if (c >= 97 && c <= 122) return ((c - 97 + shift) % 26) + 97;
      return c;
    }));
  }

  static List<String> scanTextForSecrets(String text) {
    final alerts = <String>[];
    final rules = <String, RegExp>{
      'AWS Access Key ID': RegExp(r'AKIA[0-9A-Z]{16}'),
      'Private Key Material': RegExp(r'-----BEGIN (RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY-----'),
      'Google / Firebase API Key': RegExp(r'AIza[0-9A-Za-z\-_]{35}'),
      'GitHub Personal/App Token': RegExp(r'(ghp|gho|ghu|ghs|ghr)_[0-9A-Za-z]{36}'),
      'Stripe Live Secret': RegExp(r'sk_live_[0-9a-zA-Z]{24,}'),
      'Hardcoded JWT Token': RegExp(r'eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'),
      'Slack Token': RegExp(r'xox[baprs]-[0-9A-Za-z-]{10,}'),
      'Database URI w/ Credentials': RegExp(r'(mongodb(\+srv)?|postgres(ql)?|mysql|redis)://[^:\s]+:[^@\s]+@[^\s]+'),
      'Unsafe Command Execution Sink': RegExp(r'(shell\s*=\s*True|os\.system\(|eval\(|exec\()'),
    };
    rules.forEach((label, rx) {
      final matches = rx.allMatches(text).take(5).map((m) => m.group(0)!).toList();
      for (final m in matches) {
        final masked = m.length > 18 ? '${m.substring(0, 8)}...${m.substring(m.length - 4)}' : m;
        alerts.add('$label: $masked');
      }
    });
    return alerts;
  }

  static Future<String> scanDirectoryForSecrets(String dirPath) async {
    final dir = Directory(dirPath);
    if (!await dir.exists()) return 'Directory not found: $dirPath';
    final buf = StringBuffer()..writeln('=== Workspace SAST & Credential Audit ===');
    int scannedFiles = 0;
    int totalAlerts = 0;

    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.git') || entity.path.contains('/.git/')) continue;
      final len = await entity.length();
      if (len > 512000) continue;
      try {
        final content = await entity.readAsString();
        scannedFiles++;
        final alerts = scanTextForSecrets(content);
        if (alerts.isNotEmpty) {
          totalAlerts += alerts.length;
          buf.writeln('\n[FILE] ${p.relative(entity.path, from: dirPath)}');
          for (final a in alerts) {
            buf.writeln('  [ALERT] $a');
          }
        }
      } catch (_) {}
    }

    buf.writeln('\nAudit Completed: $scannedFiles files inspected | $totalAlerts findings.');
    return buf.toString();
  }

  static Future<String> inspectBinaryFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return 'File not found: $filePath';
    final bytes = await file.readAsBytes();
    final len = bytes.length;

    String magic = 'Unrecognized / Raw Data';
    if (len >= 4) {
      if (bytes[0] == 0x7F && bytes[1] == 0x45 && bytes[2] == 0x4C && bytes[3] == 0x46) {
        final is64 = len > 4 && bytes[4] == 2;
        String arch = 'Unknown';
        if (len >= 20) {
          final eMachine = bytes[18] | (bytes[19] << 8);
          switch (eMachine) {
            case 0xB7:
              arch = 'AArch64 (ARM64)';
              break;
            case 0x28:
              arch = 'ARM 32-bit';
              break;
            case 0x3E:
              arch = 'x86-64';
              break;
            case 0x03:
              arch = 'x86';
              break;
            case 0xF3:
              arch = 'RISC-V';
              break;
          }
        }
        magic = 'ELF Binary (${is64 ? "64-bit" : "32-bit"}, Arch: $arch)';
      } else if (bytes[0] == 0x50 && bytes[1] == 0x4B && bytes[2] == 0x03 && bytes[3] == 0x04) {
        magic = 'ZIP / APK / JAR Container';
      } else if (bytes[0] == 0x64 && bytes[1] == 0x65 && bytes[2] == 0x78 && bytes[3] == 0x0A) {
        magic = 'Android Dalvik Executable (DEX)';
      } else if (bytes[0] == 0x4D && bytes[1] == 0x5A) {
        magic = 'Windows PE/MZ Binary';
      } else if (bytes[0] == 0x25 && bytes[1] == 0x50 && bytes[2] == 0x44 && bytes[3] == 0x46) {
        magic = 'PDF Document';
      } else if (len >= 16 && utf8.decode(bytes.sublist(0, 15), allowMalformed: true).startsWith('SQLite format 3')) {
        magic = 'SQLite 3 Database';
      }
    }

    final freq = List<int>.filled(256, 0);
    for (final b in bytes) {
      freq[b]++;
    }
    double entropy = 0.0;
    if (len > 0) {
      for (final f in freq) {
        if (f == 0) continue;
        final prob = f / len;
        entropy -= prob * (log(prob) / ln2);
      }
    }

    final sha256Hex = sha256.convert(bytes).toString();
    final md5Hex = md5.convert(bytes).toString();

    final dumpBuf = StringBuffer();
    final previewLen = min(384, len);
    for (int i = 0; i < previewLen; i += 16) {
      final end = min(i + 16, previewLen);
      final slice = bytes.sublist(i, end);
      final hexPart = slice.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ').padRight(48);
      final asciiPart = slice.map((b) => (b >= 32 && b <= 126) ? String.fromCharCode(b) : '.').join();
      dumpBuf.writeln('${i.toRadixString(16).padLeft(8, '0')}  $hexPart  |$asciiPart|');
    }

    final strings = <String>[];
    final cur = BytesBuilder();
    for (final b in bytes.take(512000)) {
      if (b >= 32 && b <= 126) {
        cur.addByte(b);
      } else {
        if (cur.length >= 6) {
          strings.add(ascii.decode(cur.toBytes()));
          if (strings.length >= 100) break;
        }
        cur.clear();
      }
    }
    if (cur.length >= 6 && strings.length < 100) {
      strings.add(ascii.decode(cur.toBytes()));
    }

    final out = StringBuffer()
      ..writeln('=== Binary & File Forensic Analysis ===')
      ..writeln('Path:       $filePath')
      ..writeln('Size:       $len bytes (${(len / 1024).toStringAsFixed(2)} KB)')
      ..writeln('Format:     $magic')
      ..writeln('Entropy:    ${entropy.toStringAsFixed(3)} / 8.000 ${entropy > 7.2 ? "[HIGH ENTROPY: Packed/Encrypted]" : ""}')
      ..writeln('CRC32:      0x${_crc32(bytes).toRadixString(16).padLeft(8, '0').toUpperCase()}')
      ..writeln('MD5:        $md5Hex')
      ..writeln('SHA-256:    $sha256Hex')
      ..writeln('\n--- Hexadecimal Dump (First $previewLen Bytes) ---')
      ..write(dumpBuf.toString())
      ..writeln('\n--- Extracted Printable Strings (${strings.length} sample) ---')
      ..writeln(strings.join('\n'));

    return out.toString();
  }

  static Future<String> runFullReconPipeline({
    required String target,
    required ShellConfig shellConfig,
    required String projectDir,
  }) async {
    final host = target.trim().replaceFirst(RegExp(r'^https?://'), '').split('/').first.split(':').first;
    final url = target.trim().startsWith('http') ? target.trim() : 'https://${target.trim()}';
    final buf = StringBuffer()
      ..writeln('# 101 HUB IDE — Automated Security Assessment Report')
      ..writeln('**Target:** `$target` | **Timestamp (UTC):** `${DateTime.now().toUtc().toIso8601String()}`\n');

    buf.writeln(await dnsLookup(host));
    buf.writeln('\n');
    buf.writeln(await rdapWhoisLookup(host));
    buf.writeln('\n');
    buf.writeln(await sslAudit(host));
    buf.writeln('\n');
    buf.writeln(await scanPorts(host: host, ports: [21, 22, 23, 25, 53, 80, 110, 143, 443, 445, 3306, 3389, 5432, 6379, 8080, 8443]));
    buf.writeln('\n');
    buf.writeln(await httpSecurityAudit(url));
    buf.writeln('\n');
    buf.writeln(await subdomainEnum(host));

    return buf.toString();
  }
}
