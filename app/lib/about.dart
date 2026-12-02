// NexSpeed — About screen. by WSNex
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'updater.dart';
import 'widgets.dart';

const siteUrl = 'https://nexspeed.github.io/';
const wsnexUrl = 'https://wsnex.github.io/';
const whatsappUrl = 'https://wa.me/923396258977';
const whatsappText = '0339 6258977';
const emailAddr = 'rskacademy159@gmail.com';

Future<void> _open(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Returns true when the user asks to check for updates.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap, {Widget? trailing}) =>
        ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Icon(icon, color: C.dl),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub, style: const TextStyle(color: C.mut, fontSize: 12)),
          trailing: trailing ?? const Icon(Icons.open_in_new, size: 16, color: C.mut),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: C.bg,
        title: const Text('About', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 16), children: [
              Box(
                child: Row(children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                        color: C.tile,
                        border: Border.all(color: C.line),
                        borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.speed, color: C.dl, size: 34),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text.rich(TextSpan(children: [
                        TextSpan(text: 'Nex', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        TextSpan(
                            text: 'Speed',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: C.dl)),
                      ])),
                      Text('Version $appVersion',
                          style: TextStyle(color: C.mut, fontSize: 12)),
                      SizedBox(height: 2),
                      Text('Internet speed test — download, upload, ping, jitter, IP, ISP and shared vs dedicated check.',
                          style: TextStyle(fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
              gap,
              Box(
                title: 'App',
                child: Column(children: [
                  tile(Icons.public, 'Website', 'nexspeed.github.io', () => _open(siteUrl)),
                  tile(Icons.system_update, 'Check for updates', 'Get the latest version',
                      () => Navigator.pop(context, true),
                      trailing: const Icon(Icons.chevron_right, color: C.mut)),
                  tile(Icons.download, 'Download for other devices',
                      'Android, Windows, macOS, Linux, iPhone', () => _open('${siteUrl}download/')),
                  tile(Icons.link, 'Copy app link', 'Share NexSpeed with friends', () async {
                    await Clipboard.setData(const ClipboardData(text: siteUrl));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(const SnackBar(content: Text('Link copied')));
                    }
                  }, trailing: const Icon(Icons.copy, size: 16, color: C.mut)),
                ]),
              ),
              gap,
              Box(
                title: 'Developed by',
                child: Column(children: [
                  tile(Icons.business, 'WSNex', 'Software house · wsnex.github.io', () => _open(wsnexUrl)),
                  tile(Icons.chat, 'WhatsApp', whatsappText, () => _open(whatsappUrl)),
                  tile(Icons.mail_outline, 'Email', emailAddr, () => _open('mailto:$emailAddr')),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 6, 4, 2),
                    child: Text('Need a custom app, POS or website? WSNex builds software for businesses.',
                        style: TextStyle(color: C.mut, fontSize: 12)),
                  ),
                ]),
              ),
              gap,
              Box(
                title: 'Privacy',
                child: const Text(
                    'No account and no tracking. Your results stay on this device. '
                    'Tests use Cloudflare and speedtest.net servers; IP details come from Cloudflare, '
                    'ipify, ipwho.is and RIPE.',
                    style: TextStyle(color: C.mut, fontSize: 13)),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => showLicensePage(
                    context: context, applicationName: 'NexSpeed', applicationVersion: appVersion),
                child: const Text('Open-source licenses'),
              ),
              const Text('© 2026 WSNex. All rights reserved.',
                  textAlign: TextAlign.center, style: TextStyle(color: C.mut, fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}
