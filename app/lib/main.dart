// NexSpeed — internet speed test for Android & Windows. by WSNex
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'engine.dart';
import 'widgets.dart';
import 'updater.dart';
import 'about.dart';

void main() => runApp(const NexSpeedApp());

class NexSpeedApp extends StatelessWidget {
  const NexSpeedApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NexSpeed',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: C.bg,
          colorScheme: const ColorScheme.dark(primary: C.dl, surface: C.card),
        ),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<TestServer> servers = [];
  TestServer? server;
  bool findingServer = true;
  NetInfo? info;

  bool running = false;
  String phase = 'Finding best server…';
  double gaugeVal = 0;
  Color gaugeColor = C.dl;
  double? dl, up, ping, jitter, loadedPing;
  int dataBytes = 0;
  List<double> sDl = [], sUp = [];
  Verdict? verdict;
  List<HistItem> hist = [];
  UpdateInfo? update;
  double? updProgress; // null = not downloading
  bool checkingUpdate = false;
  String updMsg = '';
  String lastText = '';

  @override
  void initState() {
    super.initState();
    _loadHist();
    _loadInfo();
    _loadServers();
    _checkUpdate();
  }

  Future<void> _loadInfo() async {
    final i = await fetchInfo();
    if (mounted) setState(() => info = i);
  }

  Future<void> _loadServers() async {
    setState(() {
      findingServer = true;
      phase = 'Finding best server…';
    });
    final list = await fetchServers();
    await Future.wait(list.map(measureLatency));
    list.sort((a, b) => (a.latency ?? 1e9).compareTo(b.latency ?? 1e9));
    if (!mounted) return;
    setState(() {
      servers = list;
      server = list.firstWhere((s) => s.latency != null, orElse: () => list.first);
      findingServer = false;
      phase = 'Ready';
    });
  }

  Future<void> _loadHist() async {
    try {
      final p = await SharedPreferences.getInstance();
      final l = p.getStringList('hist') ?? [];
      if (mounted) {
        setState(() => hist = l.map(HistItem.fromJson).whereType<HistItem>().toList());
      }
    } catch (_) {}
  }

  Future<void> _saveHist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList('hist', hist.take(30).map((h) => jsonEncode(h.toJson())).toList());
    } catch (_) {}
  }

  Future<void> _start() async {
    final s = server;
    if (s == null || running) return;
    setState(() {
      running = true;
      dl = up = ping = jitter = loadedPing = null;
      verdict = null;
      sDl = [];
      sUp = [];
      dataBytes = 0;
      phase = 'Measuring ping…';
      gaugeVal = 0;
      gaugeColor = C.pg;
    });
    try {
      final p = await runPing(s, (v) {
        if (mounted) setState(() => phase = 'Ping ${v.toStringAsFixed(0)} ms');
      });
      setState(() {
        ping = p.ping;
        jitter = p.jitter;
        phase = 'Connecting to server…';
      });
      await probeServer(s);
      setState(() {
        phase = 'Download…';
        gaugeColor = C.dl;
      });
      final d = await runDownload(s, (m) {
        if (mounted) {
          setState(() {
            gaugeVal = m;
            sDl = [...sDl, m];
          });
        }
      });
      if (d.bytes < 100000) {
        throw Exception('This server sent no data. Try another server.');
      }
      final ls = [...d.loaded]..sort();
      final lp = ls.isEmpty ? p.ping : ls[ls.length ~/ 2];
      setState(() {
        dl = d.mbps;
        loadedPing = lp;
        gaugeVal = 0;
        phase = 'Upload…';
        gaugeColor = C.up;
      });
      await Future.delayed(const Duration(milliseconds: 400));
      final u = await runUpload(s, (m) {
        if (mounted) {
          setState(() {
            gaugeVal = m;
            sUp = [...sUp, m];
          });
        }
      });
      final v = classify(
          dl: d.mbps,
          up: u.mbps,
          ping: p.ping,
          jitter: p.jitter,
          loaded: lp,
          dlS: d.samples,
          upS: u.samples);
      final now = DateTime.now();
      final t = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final i = info;
      setState(() {
        up = u.mbps;
        dataBytes = d.bytes + u.bytes;
        verdict = v;
        phase = 'Done';
        hist.insert(0, HistItem(t, s.label, v.label.replaceFirst('Likely ', ''), d.mbps, u.mbps,
            p.ping, p.jitter));
        lastText = 'NexSpeed result ($t)\n'
            'Server: ${s.label} — ${s.place}\n'
            'Download: ${fmtMbps(d.mbps)} Mbps\n'
            'Upload: ${fmtMbps(u.mbps)} Mbps\n'
            'Ping: ${p.ping.toStringAsFixed(0)} ms (under load ${lp.toStringAsFixed(0)} ms)\n'
            'Jitter: ${p.jitter.toStringAsFixed(1)} ms\n'
            'Link: ${v.label} (${v.score}/100)\n'
            'ISP: ${i?.isp ?? '-'}\n'
            'Network: ${(i?.upstream.isEmpty ?? true) ? '-' : i!.upstream} (${i?.asn ?? '-'})\n'
            'IPv4: ${i?.ip4 ?? '-'}\nIPv6: ${(i?.ip6.isEmpty ?? true) ? '-' : i!.ip6}\n'
            'NAT: ${i?.natStatus ?? '-'}';
      });
      _saveHist();
    } catch (e) {
      if (mounted) {
        setState(() => phase = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() {
          running = false;
          gaugeVal = 0;
        });
      }
    }
  }

  void _pickServer() {
    showModalBottomSheet(
      context: context,
      backgroundColor: C.card,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            for (final s in servers)
              ListTile(
                dense: true,
                selected: identical(s, server),
                selectedColor: C.dl,
                leading: Icon(s.kind == 'cloudflare' ? Icons.cloud_outlined : Icons.dns_outlined),
                title: Text(s.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    s.distanceKm == null
                        ? s.place
                        : '${s.place} · ${s.distanceKm!.toStringAsFixed(0)} km',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                trailing: Text(
                    s.latency == null ? 'no reply' : '${s.latency!.toStringAsFixed(0)} ms',
                    style: TextStyle(color: s.latency == null ? C.bad : C.pg)),
                onTap: () {
                  setState(() => server = s);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ sections
  Future<void> _checkUpdate({bool manual = false}) async {
    setState(() {
      checkingUpdate = true;
      updMsg = '';
    });
    final u = await checkForUpdate();
    if (!mounted) return;
    setState(() {
      checkingUpdate = false;
      update = u;
      if (manual && u == null) updMsg = 'You have the latest version';
    });
  }

  Future<void> _doUpdate() async {
    final u = update;
    if (u == null || updProgress != null) return;
    setState(() {
      updProgress = 0;
      updMsg = '';
    });
    try {
      await installUpdate(u, (p) {
        if (mounted) setState(() => updProgress = p);
      });
    } catch (e) {
      if (mounted) setState(() => updMsg = e is UpdateError ? e.message : 'Update failed: $e');
    } finally {
      if (mounted) setState(() => updProgress = null);
    }
  }

  Widget _updateBanner() {
    final u = update!;
    final notes = u.notes.split('\n').where((l) => l.trim().isNotEmpty).take(3).join('\n');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0E2A33),
        border: Border.all(color: C.dl),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        const Icon(Icons.system_update, color: C.dl),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Update available: v${u.version}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            if (notes.isNotEmpty)
              Text(notes,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.mut, fontSize: 12)),
            if (updMsg.isNotEmpty && updProgress == null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(updMsg, style: const TextStyle(color: C.pg, fontSize: 12)),
                  TextButton(
                    onPressed: openReleasesPage,
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 30)),
                    child: const Text('Download page', style: TextStyle(fontSize: 12)),
                  ),
                ]),
              ),
            if (updProgress != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: LinearProgressIndicator(
                    value: updProgress == 0 ? null : updProgress,
                    minHeight: 6,
                    backgroundColor: C.line,
                    color: C.dl),
              ),
          ]),
        ),
        const SizedBox(width: 10),
        FilledButton(
          onPressed: updProgress != null ? null : _doUpdate,
          style: FilledButton.styleFrom(
              backgroundColor: C.dl, foregroundColor: const Color(0xFF04222A)),
          child: Text(updProgress == null
              ? 'Update'
              : '${((updProgress ?? 0) * 100).toStringAsFixed(0)}%'),
        ),
      ]),
    );
  }

  Widget _footer() => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            TextButton(
              onPressed: _openAbout,
              child: const Text('NexSpeed v$appVersion · by WSNex',
                  style: TextStyle(color: C.mut, fontSize: 12)),
            ),
            TextButton(
              onPressed: checkingUpdate ? null : () => _checkUpdate(manual: true),
              child: Text(checkingUpdate ? 'Checking…' : 'Check for updates',
                  style: const TextStyle(fontSize: 12)),
            ),
            if (updMsg.isNotEmpty)
              Text(updMsg, style: const TextStyle(color: C.up, fontSize: 12)),
          ],
        ),
      );

  Future<void> _openAbout() async {
    final check = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const AboutScreen()));
    if (check == true && mounted) _checkUpdate(manual: true);
  }

  Widget _header() {
    final i = info;
    return Row(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Image.asset('assets/icon/icon.png', width: 28, height: 28),
      ),
      const SizedBox(width: 8),
      const Expanded(
        child: Text.rich(TextSpan(children: [
          TextSpan(text: 'Nex', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          TextSpan(
              text: 'Speed',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: C.dl)),
          TextSpan(text: '   by WSNex', style: TextStyle(fontSize: 11, color: C.mut)),
        ])),
      ),
      Text(i == null ? 'Detecting…' : i.linkType,
          style: const TextStyle(color: C.mut, fontSize: 12)),
      IconButton(
        tooltip: 'About',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.info_outline, color: C.mut),
        onPressed: _openAbout,
      ),
    ]);
  }

  Widget _gaugeCard() => Box(
        child: Column(children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Gauge(value: gaugeVal, color: gaugeColor, phase: phase),
          ),
          SizedBox(
            height: 44,
            child: FilledButton(
              onPressed: running || findingServer ? null : _start,
              style: FilledButton.styleFrom(
                  backgroundColor: C.dl,
                  foregroundColor: const Color(0xFF04222A),
                  padding: const EdgeInsets.symmetric(horizontal: 30)),
              child: Text(
                  running
                      ? 'Testing…'
                      : findingServer
                          ? 'Please wait…'
                          : (verdict == null ? 'Start test' : 'Test again'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      );

  Widget _serverCard() {
    final s = server;
    return Box(
      title: 'Test server',
      action: TextButton(
        onPressed: running || findingServer ? null : _pickServer,
        child: const Text('Change'),
      ),
      child: Row(children: [
        Icon(s?.kind == 'cloudflare' ? Icons.cloud_outlined : Icons.dns_outlined, color: C.dl),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s == null ? 'Searching…' : s.label,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            Text(
              s == null
                  ? ''
                  : [
                      s.place,
                      if (s.distanceKm != null) '${s.distanceKm!.toStringAsFixed(0)} km',
                      s.hostOnly,
                    ].join(' · '),
              style: const TextStyle(color: C.mut, fontSize: 12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ]),
        ),
        if (s?.latency != null)
          Text('${s!.latency!.toStringAsFixed(0)} ms',
              style: const TextStyle(color: C.pg, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _statsCard() => Box(
        child: LayoutBuilder(builder: (ctx, bc) {
          final cols = bc.maxWidth > 430 ? 3 : 2;
          final w = (bc.maxWidth - (cols - 1) * 8) / cols;
          String? f(double? v, [int d = 0]) => v?.toStringAsFixed(d);
          return Column(children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              StatTile(label: 'Download', value: dl == null ? null : fmtMbps(dl!), unit: 'Mbps', width: w, color: C.dl),
              StatTile(label: 'Upload', value: up == null ? null : fmtMbps(up!), unit: 'Mbps', width: w, color: C.up),
              StatTile(label: 'Ping (idle)', value: f(ping), unit: 'ms', width: w, color: C.pg),
              StatTile(label: 'Jitter', value: f(jitter, 1), unit: 'ms', width: w, color: C.pg),
              StatTile(label: 'Ping under load', value: f(loadedPing), unit: 'ms', width: w),
              StatTile(
                  label: 'Data used',
                  value: dataBytes == 0 ? null : (dataBytes / 1e6).toStringAsFixed(0),
                  unit: 'MB',
                  width: w),
            ]),
            const SizedBox(height: 8),
            Spark(dl: sDl, up: sUp),
          ]);
        }),
      );

  Widget _verdictCard() {
    final v = verdict;
    final col = v == null
        ? C.mut
        : v.score >= 70
            ? C.up
            : v.score >= 40
                ? C.pg
                : C.bad;
    return Box(
      title: 'Link type: shared or dedicated?',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(99)),
            child: Text(v?.label ?? 'Run a test',
                style: TextStyle(color: col, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LinearProgressIndicator(
                  value: (v?.score ?? 0) / 100,
                  minHeight: 8,
                  backgroundColor: C.line,
                  color: col),
            ),
          ),
          if (v != null) ...[
            const SizedBox(width: 8),
            Text('${v.score}/100', style: const TextStyle(color: C.mut, fontSize: 12)),
          ],
        ]),
        const SizedBox(height: 6),
        for (final w in v?.why ??
            const [
              'Dedicated lines are usually symmetric (upload ≈ download), with steady speed, low jitter and little extra delay under load.'
            ])
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text('•  $w', style: const TextStyle(color: C.mut, fontSize: 13)),
          ),
        const SizedBox(height: 4),
        const Text(
            'Estimate from your test results — your ISP contract decides the real type. '
            'Test on LAN cable with other devices idle for best accuracy.',
            style: TextStyle(color: C.mut, fontSize: 11)),
      ]),
    );
  }

  Widget _infoCard() {
    final i = info;
    final s = server;
    return Box(
      title: 'Connection & IP',
      action: IconButton(
        tooltip: 'Refresh',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.refresh, size: 18, color: C.mut),
        onPressed: () {
          setState(() => info = null);
          _loadInfo();
        },
      ),
      child: Column(children: [
        KV('Public IPv4', i == null ? '' : (i.ip4.isEmpty ? 'Not detected' : i.ip4)),
        KV('Public IPv6', i == null ? '' : (i.ip6.isEmpty ? 'Not available' : i.ip6)),
        KV('ISP', i?.isp ?? ''),
        if (i != null && i.registeredTo.isNotEmpty && i.registeredTo != i.isp)
          KV('IP registered to', i.registeredTo),
        KV('Network / upstream',
            i == null ? '' : (i.upstream.isEmpty ? i.asn : '${i.upstream} · ${i.asn}')),
        KV('Your location', i == null ? '' : (i.location.isEmpty ? 'Unknown' : i.location)),
        KV('NAT / CGNAT', i?.natStatus ?? ''),
        KV('Network', i?.linkType ?? ''),
        KV('Local IP', i == null ? '' : (i.local.isEmpty ? 'Unknown' : i.local.join('\n'))),
        KV('Cloudflare edge',
            i == null ? '' : (i.colo.isEmpty ? 'Unknown' : '${iata[i.colo] ?? i.colo} (${i.colo})')),
        KV('Test server', s == null ? '' : '${s.label} · ${s.host}'),
        KV('Protocol', i == null ? '' : (i.proto.isEmpty ? 'HTTPS' : i.proto)),
      ]),
    );
  }

  Widget _histCard() => Box(
        title: 'History',
        action: Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
            onPressed: lastText.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: lastText));
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('Result copied')));
                  },
            child: const Text('Copy result'),
          ),
          TextButton(
            onPressed: hist.isEmpty
                ? null
                : () {
                    setState(() => hist = []);
                    _saveHist();
                  },
            child: const Text('Clear'),
          ),
        ]),
        child: hist.isEmpty
            ? const Text('No tests yet.', style: TextStyle(color: C.mut, fontSize: 13))
            : Column(children: [
                _hRow(['Time', 'Down', 'Up', 'Ping', 'Type'], head: true),
                for (final h in hist.take(15))
                  _hRow([
                    h.time,
                    fmtMbps(h.dl),
                    fmtMbps(h.up),
                    h.ping.toStringAsFixed(0),
                    h.type,
                  ]),
              ]),
      );

  Widget _hRow(List<String> c, {bool head = false}) {
    final st = TextStyle(
        fontSize: head ? 11 : 12,
        color: head ? C.mut : C.ink,
        fontWeight: head ? FontWeight.w600 : FontWeight.w400);
    const flex = [3, 2, 2, 2, 3];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        for (var k = 0; k < c.length; k++)
          Expanded(
            flex: flex[k],
            child: Text(c[k],
                style: st,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: k == 0 || k == 4 ? TextAlign.left : TextAlign.right),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (ctx, bc) {
          final wide = bc.maxWidth >= 820;
          final left = <Widget>[_gaugeCard(), gap, _serverCard()];
          final right = <Widget>[_statsCard(), gap, _verdictCard()];
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _header(),
                  gap,
                  if (update != null) ...[_updateBanner(), gap],
                  if (wide)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
                      gap,
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
                    ])
                  else ...[
                    ...left,
                    gap,
                    ...right,
                  ],
                  gap,
                  if (wide)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: _infoCard()),
                      gap,
                      Expanded(child: _histCard()),
                    ])
                  else ...[
                    _infoCard(),
                    gap,
                    _histCard(),
                  ],
                  _footer(),
                ]),
              ),
            ),
          );
        }),
      ),
    );
  }
}
