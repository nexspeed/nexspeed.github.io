# NexSpeed — Internet Speed Test (by WSNex)

Website: **https://nexspeed.github.io/** (after GitHub Pages is on)

Free speed test: download, upload, ping, jitter, ping under load, public IP (IPv4/IPv6),
ISP, ASN, and a shared vs dedicated line score. Web + Android + Windows.

## Repo layout

| Path | What |
|---|---|
| `index.html`, `*/index.html` | Website pages (generated — edit `tools/build_site.py`, not the HTML) |
| `assets/` | Shared CSS, speed-test JS, icons, social image |
| `sitemap.xml`, `robots.txt`, `manifest.webmanifest`, `sw.js`, `404.html` | SEO + installable web app |
| `tools/build_site.py` | Site generator: page text, titles, descriptions, FAQ, schema |
| `app/` | Flutter app (Android + Windows) |
| `.github/workflows/build.yml` | Builds APK + Windows zip; a `v*` tag publishes a Release |

## Turn the website on at nexspeed.github.io (one time)

1. Create a free GitHub organization named **nexspeed**: https://github.com/organizations/new
2. This repo → **Settings → General → Danger Zone → Transfer** → owner `nexspeed`.
3. **Settings → General → Repository name** → `nexspeed.github.io` → Rename.
4. **Change visibility → Public.**
5. **Settings → Pages → Deploy from a branch → `main`, `/ (root)` → Save.**
6. Open https://nexspeed.github.io/ after 1–2 minutes.

## Publish the apps (download links on the site)

**Actions → Build NexSpeed apps → Run workflow** builds only (files under Artifacts).
To put them on the Download page, create a release tag:
**Releases → Draft a new release → tag `v1.0.0` → Publish.** The workflow builds and attaches
`app-arm64-v8a-release.apk`, `app-armeabi-v7a-release.apk` and `NexSpeed-Windows.zip`.

## Edit pages / SEO

```bash
python tools/build_site.py   # needs Python 3 + Pillow (pip install pillow)
```
Commit and push the regenerated files.
When you buy a domain (e.g. Jan 2027): change `BASE` at the top of `tools/build_site.py`,
add a `CNAME` file with the domain, rebuild, push, and set the domain in Settings → Pages.

## SEO checklist after going live

- [ ] **Google Search Console** → Add property (URL prefix) → verify with the
      HTML-tag method (paste the tag into the `<head>` template in `build_site.py`) → submit `sitemap.xml`.
- [ ] **Bing Webmaster Tools** → import from Google Search Console → submit sitemap.
- [ ] Share the link on your WSNex site, Facebook page, WhatsApp channel and tech groups (backlinks).
- [ ] Post the tool on forums where people ask "internet slow / PTCL speed / shared or dedicated".
- [ ] Re-test pages with PageSpeed Insights (https://pagespeed.web.dev) and Rich Results Test.
- [ ] Every few months: update content/FAQs and the `lastmod` (rebuild does it).
