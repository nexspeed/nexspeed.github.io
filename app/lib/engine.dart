// NexSpeed engine — servers, ping, download, upload, IP info, link classifier.
// by WSNex
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const _ua =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36 NexSpeed/1.0';
final _rnd = Random();

HttpClient _client() => HttpClient()
  ..userAgent = _ua
  ..connectionTimeout = const Duration(seconds: 6)
  ..idleTimeout = const Duration(seconds: 5);

Future<String> getText(String url,
    {Duration timeout = const Duration(seconds: 8)}) async {
  final c = _client();
  try {
    final req = await c.getUrl(Uri.parse(url)).timeout(timeout);
    final res = await req.close().timeout(timeout);
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpException('HTTP ${res.statusCode}');
    }
    return await res.transform(utf8.decoder).join().timeout(timeout);
  } finally {
    c.close(force: true);
  }
}

Future<T?> _safe<T>(Future<T> f) async {
  try {
    return await f;
  } catch (_) {
    return null;
  }
}

Map<String, dynamic> _json(String? t) {
  if (t == null) return {};
  try {
    final v = jsonDecode(t);
    return v is Map<String, dynamic> ? v : {};
  } catch (_) {
    return {};
  }
}

String fmtMbps(double v) => v >= 100
    ? v.toStringAsFixed(0)
    : v >= 10
        ? v.toStringAsFixed(1)
        : v.toStringAsFixed(2);

const iata = {
  'KHI': 'Karachi, PK', 'LHE': 'Lahore, PK', 'ISB': 'Islamabad, PK',
  'DXB': 'Dubai, AE', 'AUH': 'Abu Dhabi, AE', 'FJR': 'Fujairah, AE',
  'MCT': 'Muscat, OM', 'DOH': 'Doha, QA', 'BAH': 'Bahrain', 'KWI': 'Kuwait',
  'RUH': 'Riyadh, SA', 'JED': 'Jeddah, SA', 'DMM': 'Dammam, SA',
  'BOM': 'Mumbai, IN', 'DEL': 'New Delhi, IN', 'MAA': 'Chennai, IN',
  'BLR': 'Bangalore, IN', 'HYD': 'Hyderabad, IN', 'CCU': 'Kolkata, IN',
  'SIN': 'Singapore', 'HKG': 'Hong Kong', 'FRA': 'Frankfurt, DE',
  'LHR': 'London, GB', 'AMS': 'Amsterdam, NL', 'CDG': 'Paris, FR',
  'MRS': 'Marseille, FR', 'IST': 'Istanbul, TR', 'MXP': 'Milan, IT',
  'KBL': 'Kabul, AF', 'CMB': 'Colombo, LK', 'DAC': 'Dhaka, BD',
  'KTM': 'Kathmandu, NP', 'NRT': 'Tokyo, JP', 'IAD': 'Ashburn, US',
  'LAX': 'Los Angeles, US',
};

// ---------------------------------------------------------------- servers
class TestServer {
  final String kind; // 'cloudflare' or 'ookla'
  final String name; // city
  final String sponsor; // ISP running the server
  final String country;
  final String host; // host:port
  final bool https;
  final String? legacyUpload;
  final double? distanceKm;
  double? latency;
  bool legacy = false;
  InternetAddress? addr;

  TestServer({
    required this.kind,
    required this.name,
    required this.sponsor,
    required this.country,
    required this.host,
    required this.https,
    this.legacyUpload,
    this.distanceKm,
  });

  factory TestServer.cloudflare() => TestServer(
      kind: 'cloudflare',
      name: 'Nearest edge',
      sponsor: 'Cloudflare',
      country: 'Auto',
      host: 'speed.cloudflare.com:443',
      https: true);

  factory TestServer.fromOokla(Map m) {
    final h = m['host'];
    if (h == null || '$h'.isEmpty) throw const FormatException('no host');
    return TestServer(
      kind: 'ookla',
      name: '${m['name'] ?? ''}',
      sponsor: '${m['sponsor'] ?? ''}',
      country: '${m['country'] ?? ''}',
      host: '$h',
      https: '${m['https_functional']}' == '1' || m['https_functional'] == true,
      legacyUpload: m['url']?.toString(),
      distanceKm: double.tryParse('${m['distance']}'),
    );
  }

  String get label => kind == 'cloudflare' ? 'Cloudflare' : sponsor;
  String get place => kind == 'cloudflare' ? 'Nearest edge (auto)' : '$name, $country';
  String get hostOnly => host.split(':').first;
  int get port {
    final p = host.split(':');
    return p.length > 1 ? int.tryParse(p[1]) ?? (https ? 443 : 80) : (https ? 443 : 80);
  }

  String get _scheme => https ? 'https' : 'http';

  Uri dlUri(int bytes) {
    final r = _rnd.nextInt(1 << 31);
    if (kind == 'cloudflare') {
      return Uri.parse('https://speed.cloudflare.com/__down?bytes=$bytes&r=$r');
    }
    if (legacy) return Uri.parse('http://$host/speedtest/random4000x4000.jpg?x=$r');
    return Uri.parse('$_scheme://$host/download?nocache=$r&size=$bytes');
  }

  Uri ulUri() {
    final r = _rnd.nextInt(1 << 31);
    if (kind == 'cloudflare') return Uri.parse('https://speed.cloudflare.com/__up?r=$r');
    if (legacy && legacyUpload != null) return Uri.parse('${legacyUpload!}?x=$r');
    return Uri.parse('$_scheme://$host/upload?nocache=$r');
  }
}

/// Cloudflare + nearby speedtest.net (Ookla) servers, e.g. PTCL, Nayatel, Jazz.
Future<List<TestServer>> fetchServers() async {
  final list = <TestServer>[TestServer.cloudflare()];
  final txt = await _safe(getText(
      'https://www.speedtest.net/api/js/servers?engine=js&limit=12&https_functional=true'));
  if (txt != null) {
    try {
      final data = jsonDecode(txt);
      if (data is List) {
        for (final m in data) {
          try {
            if (m is Map) list.add(TestServer.fromOokla(m));
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
  return list;
}

// ---------------------------------------------------------------- ping
Future<InternetAddress?> resolve(String host) async {
  try {
    final r = await InternetAddress.lookup(host).timeout(const Duration(seconds: 5));
    return r.isEmpty ? null : r.first;
  } catch (_) {
    return null;
  }
}

/// TCP connect time — a real network round trip, no HTTP overhead.
Future<double?> tcpPing(InternetAddress addr, int port) async {
  final sw = Stopwatch()..start();
  try {
    final s = await Socket.connect(addr, port, timeout: const Duration(seconds: 3));
    sw.stop();
    s.destroy();
    return sw.elapsedMicroseconds / 1000.0;
  } catch (_) {
    return null;
  }
}

Future<void> measureLatency(TestServer s) async {
  s.addr = await resolve(s.hostOnly);
  final a = s.addr;
  if (a == null) {
    s.latency = null;
    return;
  }
  double? best;
  for (var i = 0; i < 3; i++) {
    final v = await tcpPing(a, s.port);
    if (v != null && (best == null || v < best)) best = v;
  }
  s.latency = best;
}

class PingResult {
  final double ping, jitter, min;
  PingResult(this.ping, this.jitter, this.min);
}

Future<PingResult> runPing(TestServer s, void Function(double) onEach,
    {int n = 15}) async {
  s.addr ??= await resolve(s.hostOnly);
  final a = s.addr;
  if (a == null) throw Exception('Cannot find server ${s.hostOnly}');
  await tcpPing(a, s.port); // warm-up
  final v = <double>[];
  for (var i = 0; i < n; i++) {
    final p = await tcpPing(a, s.port);
    if (p != null) {
      v.add(p);
      onEach(p);
    }
    await Future.delayed(const Duration(milliseconds: 80));
  }
  if (v.isEmpty) throw Exception('Server not responding');
  final so = [...v]..sort();
  var j = 0.0;
  for (var i = 1; i < v.length; i++) {
    j += (v[i] - v[i - 1]).abs();
  }
  j = v.length > 1 ? j / (v.length - 1) : 0;
  return PingResult(so[so.length ~/ 2], j, so.first);
}

// ---------------------------------------------------------------- throughput
Future<int> _tryCount(Uri u) async {
  final c = _client();
  var n = 0;
  try {
    final req = await c.getUrl(u).timeout(const Duration(seconds: 6));
    final res = await req.close().timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) {
      await res.drain<void>();
      return 0;
    }
    await for (final ch in res.timeout(const Duration(seconds: 6))) {
      n += ch.length;
    }
  } catch (_) {
  } finally {
    c.close(force: true);
  }
  return n;
}

/// Newer Ookla servers use /download?size=, older ones /speedtest/random*.jpg
Future<void> probeServer(TestServer s) async {
  if (s.kind != 'ookla') return;
  s.legacy = false;
  final n = await _tryCount(s.dlUri(250000));
  if (n < 100000) s.legacy = true;
}

class PhaseResult {
  final double mbps;
  final List<double> samples;
  final List<double> loaded;
  final int bytes;
  PhaseResult(this.mbps, this.samples, this.loaded, this.bytes);
}

Future<(double, List<double>)> _measure(Duration dur, int Function() bytesNow,
    void Function(double) onTick) async {
  final sw = Stopwatch()..start();
  var lastB = 0, lastT = 0, warmB = 0, warmT = -1;
  final samples = <double>[];
  while (sw.elapsed < dur) {
    await Future.delayed(const Duration(milliseconds: 250));
    final now = sw.elapsedMicroseconds;
    final b = bytesNow();
    final dt = (now - lastT) / 1e6;
    final mbps = dt > 0 ? (b - lastB) * 8 / dt / 1e6 : 0.0;
    lastB = b;
    lastT = now;
    if (now > 1500000) {
      if (warmT < 0) {
        warmT = now;
        warmB = b;
      }
      samples.add(mbps);
    }
    onTick(mbps);
  }
  final end = sw.elapsedMicroseconds;
  final b = bytesNow();
  final avg = (warmT >= 0 && end > warmT)
      ? (b - warmB) * 8 / ((end - warmT) / 1e6) / 1e6
      : b * 8 / (end / 1e6) / 1e6;
  return (avg, samples);
}

Future<PhaseResult> runDownload(TestServer s, void Function(double) onTick,
    {int streams = 6, Duration dur = const Duration(seconds: 10)}) async {
  var bytes = 0;
  var stop = false;
  final clients = <HttpClient>[];
  final loaded = <double>[];

  Future<void> worker() async {
    final c = _client();
    clients.add(c);
    while (!stop) {
      try {
        final req = await c.getUrl(s.dlUri(25000000));
        final res = await req.close();
        if (res.statusCode != 200) {
          await res.drain<void>();
          await Future.delayed(const Duration(milliseconds: 300));
          continue;
        }
        await for (final ch in res) {
          bytes += ch.length;
          if (stop) break;
        }
      } catch (_) {
        if (!stop) await Future.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  Future<void> pinger() async {
    await Future.delayed(const Duration(milliseconds: 1500));
    final a = s.addr;
    if (a == null) return;
    while (!stop) {
      final p = await tcpPing(a, s.port);
      if (p != null && !stop) loaded.add(p);
      await Future.delayed(const Duration(milliseconds: 350));
    }
  }

  final jobs = <Future<void>>[for (var i = 0; i < streams; i++) worker(), pinger()];
  final m = await _measure(dur, () => bytes, onTick);
  stop = true;
  for (final c in clients) {
    c.close(force: true);
  }
  await Future.wait<void>(jobs).timeout(const Duration(seconds: 4), onTimeout: () => <void>[]);
  return PhaseResult(m.$1, m.$2, loaded, bytes);
}

Future<PhaseResult> runUpload(TestServer s, void Function(double) onTick,
    {int streams = 4, Duration dur = const Duration(seconds: 10)}) async {
  var bytes = 0;
  var stop = false;
  final clients = <HttpClient>[];
  final chunk = Uint8List(64 * 1024);
  for (var i = 0; i < chunk.length; i++) {
    chunk[i] = _rnd.nextInt(256);
  }
  const perReq = 4 * 1024 * 1024; // exact multiple of chunk size

  Future<void> worker() async {
    final c = _client();
    clients.add(c);
    while (!stop) {
      try {
        final req = await c.postUrl(s.ulUri());
        req.headers.contentType = ContentType('application', 'octet-stream');
        req.contentLength = perReq;
        var sent = 0;
        while (sent < perReq && !stop) {
          req.add(chunk);
          await req.flush();
          sent += chunk.length;
          bytes += chunk.length;
        }
        if (stop) {
          req.abort();
          break;
        }
        final res = await req.close();
        await res.drain<void>();
      } catch (_) {
        if (!stop) await Future.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  final jobs = <Future<void>>[for (var i = 0; i < streams; i++) worker()];
  final m = await _measure(dur, () => bytes, onTick);
  stop = true;
  for (final c in clients) {
    c.close(force: true);
  }
  await Future.wait<void>(jobs).timeout(const Duration(seconds: 4), onTimeout: () => <void>[]);
  return PhaseResult(m.$1, m.$2, const [], bytes);
}

// ---------------------------------------------------------------- IP / network info
String _cleanHolder(String h) => h
    .replaceFirst(RegExp(r'^[A-Z0-9][A-Z0-9-]*-(AP|AS|NET|PK)(\s+-)?\s+'), '')
    .replaceFirst(RegExp(r'^AS\d+\s+'), '')
    .replaceFirst(RegExp(r',\s*[A-Z]{2}$'), '')
    .trim();

const knownAs = {
  '17557': 'PTCL',
  '9541': 'Cybernet / StormFiber (Cyber Internet Services)',
  '56167': 'Ufone (PTML)',
  '45669': 'Jazz (Jazzworld Pakistan)',
  '24499': 'Telenor Pakistan',
  '59257': 'Zong (CMPak Limited)',
  '23674': 'Nayatel',
  '38193': 'Transworld (TW1)',
};
const ispAlias = {'PTML': 'Ufone (PTML)', 'CMPak Limited': 'Zong (CMPak Limited)'};

/// Real owner of a network number, e.g. 9541 -> Cyber Internet Services (Pvt) Ltd.
Future<String> asOwner(String asn) async {
  if (knownAs.containsKey(asn)) return knownAs[asn]!;
  final d = _json(await _safe(
      getText('https://stat.ripe.net/data/as-overview/data.json?resource=AS$asn')));
  final data = d['data'];
  if (data is Map && data['holder'] != null) {
    final h = _cleanHolder('${data['holder']}');
    if (h.isNotEmpty) return h;
  }
  final o = '${_json(await _safe(getText('https://ipinfo.io/json')))['org'] ?? ''}';
  if (o.startsWith('AS$asn')) return _cleanHolder(o.replaceFirst(RegExp(r'^AS\d+\s+'), ''));
  return '';
}
class NetInfo {
  String ip4 = '', ip6 = '', isp = '', registeredTo = '', asn = '', upstream = '', location = '', colo = '', proto = '';
  String linkType = '', natStatus = '';
  List<String> local = [];
}

Future<NetInfo> fetchInfo() async {
  final n = NetInfo();
  final metaF = _safe(getText('https://speed.cloudflare.com/meta'));
  final traceF = _safe(getText('https://speed.cloudflare.com/cdn-cgi/trace'));
  final v4F = _safe(getText('https://api.ipify.org?format=json'));
  final v6F = _safe(getText('https://api6.ipify.org?format=json',
      timeout: const Duration(seconds: 5)));
  final whoF = _safe(getText('https://ipwho.is/'));
  // Ookla's own ISP database (same name the Speedtest app shows)
  final ooklaF = _safe(getText('https://www.speedtest.net/speedtest-config.php'));
  final ifF = _safe(NetworkInterface.list(
      includeLoopback: false, type: InternetAddressType.any));

  final meta = _json(await metaF);
  final who = _json(await whoF);
  final conn = who['connection'] is Map ? who['connection'] as Map : const {};
  final trace = <String, String>{};
  for (final l in (await traceF ?? '').split('\n')) {
    final i = l.indexOf('=');
    if (i > 0) trace[l.substring(0, i)] = l.substring(i + 1);
  }
  final v4 = _json(await v4F)['ip']?.toString() ?? '';
  final v6 = _json(await v6F)['ip']?.toString() ?? '';
  final tip = trace['ip'] ?? '';
  n.ip4 = v4.contains('.') ? v4 : (tip.contains('.') ? tip : '');
  n.ip6 = v6.contains(':') ? v6 : (tip.contains(':') ? tip : '');
  n.isp = '${meta['asOrganization'] ?? conn['isp'] ?? conn['org'] ?? 'Unknown'}';
  n.isp = ispAlias[n.isp] ?? n.isp;
  n.registeredTo = n.isp;
  final ookla = await ooklaF;
  final om = ookla == null ? null : RegExp(r'<client\b[^>]*\bisp="([^"]*)"').firstMatch(ookla);
  final ooklaIsp = om?.group(1)?.trim() ?? '';
  if (ooklaIsp.isNotEmpty) n.isp = ooklaIsp;
  final asn = meta['asn'] ?? conn['asn'];
  n.asn = asn == null ? 'Unknown' : 'AS$asn';
  if (asn != null) n.upstream = await asOwner('$asn');
  n.location = [
    meta['city'] ?? who['city'],
    meta['region'] ?? who['region'],
    meta['country'] ?? who['country_code'],
  ].where((e) => e != null && '$e'.isNotEmpty).join(', ');
  final c = meta['colo'];
  n.colo = c is String ? c : (c is Map ? '${c['iata'] ?? ''}' : (trace['colo'] ?? ''));
  if (n.colo.isEmpty) n.colo = trace['colo'] ?? '';
  n.proto = [trace['http'], trace['tls']].whereType<String>().join(' · ');

  var cg = false, direct = false;
  final names = <String>[];
  for (final iface in await ifF ?? <NetworkInterface>[]) {
    for (final a in iface.addresses) {
      if (a.isLinkLocal) continue;
      n.local.add('${iface.name}: ${a.address}');
      names.add(iface.name.toLowerCase());
      if (a.type == InternetAddressType.IPv4) {
        final p = a.address.split('.').map(int.tryParse).toList();
        if (p.length == 4 && p[0] == 100 && (p[1] ?? 0) >= 64 && (p[1] ?? 0) <= 127) cg = true;
        if (a.address == n.ip4) direct = true;
      }
    }
  }
  bool has(List<String> keys) => names.any((x) => keys.any(x.contains));
  n.linkType = has(['wlan', 'wi-fi', 'wifi', 'wireless'])
      ? 'Wi-Fi'
      : has(['rmnet', 'ccmni', 'pdp', 'wwan', 'cellular'])
          ? 'Mobile data'
          : has(['eth', 'ethernet', 'en'])
              ? 'Ethernet / LAN'
              : 'Unknown';
  n.natStatus = direct
      ? 'Public IP directly on this device'
      : cg
          ? 'CGNAT — public IP shared with other users'
          : 'Behind router NAT (private LAN IP)';
  return n;
}

// ---------------------------------------------------------------- shared vs dedicated
class Verdict {
  final int score;
  final String label;
  final List<String> why;
  Verdict(this.score, this.label, this.why);
}

double _cv(List<double> a) {
  if (a.length < 3) return 1;
  final m = a.reduce((x, y) => x + y) / a.length;
  if (m == 0) return 1;
  final v = a.map((x) => (x - m) * (x - m)).reduce((x, y) => x + y) / a.length;
  return sqrt(v) / m;
}

Verdict classify({
  required double dl,
  required double up,
  required double ping,
  required double jitter,
  required double loaded,
  required List<double> dlS,
  required List<double> upS,
}) {
  var s = 0;
  final why = <String>[];
  final sym = dl > 0 ? up / dl : 0.0;
  final symP = (sym * 100).toStringAsFixed(0);
  if (sym >= 0.8) {
    s += 35;
    why.add('Upload is $symP% of download — symmetric, typical of dedicated lines.');
  } else if (sym >= 0.5) {
    s += 18;
    why.add('Upload is $symP% of download — partly symmetric.');
  } else {
    why.add('Upload is only $symP% of download — asymmetric, typical of shared broadband / GPON.');
  }
  final jt = jitter.toStringAsFixed(1);
  if (jitter < 2) {
    s += 20;
    why.add('Jitter $jt ms — very stable.');
  } else if (jitter < 6) {
    s += 10;
    why.add('Jitter $jt ms — fairly stable.');
  } else {
    why.add('Jitter $jt ms — unstable, often a busy shared line.');
  }
  final bloat = max(0.0, loaded - ping);
  final bl = bloat.toStringAsFixed(0);
  if (bloat < 15) {
    s += 20;
    why.add('Ping rises only $bl ms under load — little congestion.');
  } else if (bloat < 50) {
    s += 10;
    why.add('Ping rises $bl ms under load — some congestion.');
  } else {
    why.add('Ping rises $bl ms under load — heavy congestion / bufferbloat.');
  }
  final v = (_cv(dlS) + _cv(upS)) / 2;
  final vp = (v * 100).toStringAsFixed(0);
  if (v < 0.12) {
    s += 25;
    why.add('Speed stayed steady through the test (±$vp%).');
  } else if (v < 0.25) {
    s += 12;
    why.add('Speed varied a little (±$vp%).');
  } else {
    why.add('Speed varied a lot (±$vp%) — bandwidth is being shared.');
  }
  final label = s >= 70
      ? 'Likely dedicated'
      : s >= 40
          ? 'Mixed / semi-dedicated'
          : 'Likely shared';
  return Verdict(s, label, why);
}

// ---------------------------------------------------------------- history
class HistItem {
  final String time, server, type;
  final double dl, up, ping, jitter;
  HistItem(this.time, this.server, this.type, this.dl, this.up, this.ping, this.jitter);

  Map<String, dynamic> toJson() => {
        't': time, 's': server, 'k': type,
        'd': dl, 'u': up, 'p': ping, 'j': jitter,
      };

  static HistItem? fromJson(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      double d(String k) => (m[k] as num?)?.toDouble() ?? 0;
      return HistItem('${m['t']}', '${m['s']}', '${m['k']}', d('d'), d('u'), d('p'), d('j'));
    } catch (_) {
      return null;
    }
  }
}
