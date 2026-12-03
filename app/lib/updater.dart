// NexSpeed in-app updater — checks GitHub Releases and installs the new version.
// by WSNex
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Set at build time by CI: --dart-define=APP_VERSION=1.0.1
const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');
const _repo = 'nexspeed/nexspeed.github.io';
const releasesPage = 'https://github.com/$_repo/releases/latest';
const _ua = 'NexSpeed/$appVersion (WSNex)';
const _installer = MethodChannel('nexspeed/installer');

/// Shown to the user when an update step fails.
class UpdateError implements Exception {
  final String message;
  UpdateError(this.message);
  @override
  String toString() => message;
}

/// Android 8+: NexSpeed needs "Install unknown apps". Opens the setting and waits up to 2 minutes.
Future<void> _ensureInstallPermission() async {
  if (await _installer.invokeMethod<bool>('canInstall') == true) return;
  await _installer.invokeMethod('openInstallSettings');
  for (var i = 0; i < 120; i++) {
    await Future.delayed(const Duration(seconds: 1));
    if (await _installer.invokeMethod<bool>('canInstall') == true) return;
  }
  throw UpdateError('Allow "Install unknown apps" for NexSpeed, then tap Update again.');
}

class UpdateInfo {
  final String version; // e.g. 1.0.1
  final String notes;
  final String? assetUrl; // file for this device
  final String? assetName;
  final int size;
  UpdateInfo(this.version, this.notes, this.assetUrl, this.assetName, this.size);
}

List<int> _parse(String v) => v
    .replaceFirst(RegExp(r'^[vV]'), '')
    .split(RegExp(r'[.+\-]'))
    .take(3)
    .map((p) => int.tryParse(p) ?? 0)
    .toList();

/// true when [a] is newer than [b]
bool isNewer(String a, String b) {
  final x = _parse(a), y = _parse(b);
  for (var i = 0; i < 3; i++) {
    final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
    if (p != q) return p > q;
  }
  return false;
}

/// Which release file belongs to this device.
String _wantedAsset() {
  if (Platform.isWindows) return 'NexSpeed-Setup.exe';
  if (Platform.isMacOS) return 'NexSpeed-macOS.dmg';
  if (Platform.isLinux) return 'NexSpeed-Linux-x64.deb';
  if (Platform.isIOS) return 'NexSpeed-iOS-unsigned.ipa';
  final v = Platform.version; // ends with: on "android_arm64"
  if (v.contains('android_arm64')) return 'app-arm64-v8a-release.apk';
  if (v.contains('android_x64')) return 'app-x86_64-release.apk';
  return 'app-armeabi-v7a-release.apk';
}

/// Returns update info when a newer release exists, otherwise null.
Future<UpdateInfo?> checkForUpdate() async {
  final c = HttpClient()
    ..userAgent = _ua
    ..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await c
        .getUrl(Uri.parse('https://api.github.com/repos/$_repo/releases/latest'))
        .timeout(const Duration(seconds: 8));
    req.headers.set('Accept', 'application/vnd.github+json');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
    final tag = '${j['tag_name'] ?? ''}';
    if (tag.isEmpty || !isNewer(tag, appVersion)) return null;
    final want = _wantedAsset();
    String? url, name;
    var size = 0;
    for (final a in (j['assets'] as List? ?? const [])) {
      if (a is Map && a['name'] == want) {
        url = '${a['browser_download_url']}';
        name = '${a['name']}';
        size = (a['size'] as num?)?.toInt() ?? 0;
      }
    }
    return UpdateInfo(tag.replaceFirst(RegExp(r'^[vV]'), ''), '${j['body'] ?? ''}'.trim(), url, name, size);
  } catch (_) {
    return null;
  } finally {
    c.close(force: true);
  }
}

/// Downloads the update with progress (0..1) and starts the installer.
/// Android: opens the package installer. Windows: runs the setup and the app closes.
Future<void> installUpdate(UpdateInfo u, void Function(double) onProgress) async {
  if (u.assetUrl == null) {
    await openReleasesPage();
    return;
  }
  if (!(Platform.isAndroid || Platform.isWindows)) {
    // macOS / Linux / iOS: the browser downloads the new file
    await launchUrl(Uri.parse(u.assetUrl!), mode: LaunchMode.externalApplication);
    return;
  }
  if (Platform.isAndroid) await _ensureInstallPermission();
  final tmp = await getTemporaryDirectory();
  final dir = Directory('${tmp.path}${Platform.pathSeparator}updates');
  await dir.create(recursive: true);
  final file = File('${dir.path}${Platform.pathSeparator}${u.assetName}');
  final c = HttpClient()..userAgent = _ua;
  try {
    final req = await c.getUrl(Uri.parse(u.assetUrl!));
    final res = await req.close(); // follows GitHub's redirect to the file
    if (res.statusCode != 200) throw UpdateError('Download failed (HTTP ${res.statusCode}). Try again.');
    final total = res.contentLength > 0 ? res.contentLength : u.size;
    final sink = file.openWrite();
    var got = 0;
    await for (final ch in res) {
      sink.add(ch);
      got += ch.length;
      if (total > 0) onProgress(got / total);
    }
    await sink.close();
  } finally {
    c.close(force: true);
  }
  if (u.size > 0 && await file.length() != u.size) {
    throw UpdateError('Download was incomplete. Check your internet and try again.');
  }
  if (Platform.isAndroid) {
    try {
      await _installer.invokeMethod('install', {'path': file.path});
    } on PlatformException catch (e) {
      throw UpdateError('Could not open the installer: ${e.message ?? e.code}');
    }
  } else {
    // Inno Setup installer: closes the running app, updates in place, starts it again.
    await Process.start(file.path, ['/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
        mode: ProcessStartMode.detached);
    exit(0);
  }
}

Future<void> openReleasesPage() async {
  await launchUrl(Uri.parse(releasesPage), mode: LaunchMode.externalApplication);
}
