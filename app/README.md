# NexSpeed — by WSNex

Internet speed test app for **Android** and **Windows** (one Flutter codebase).

It shows: Download, Upload, Ping, Jitter, Ping under load, Data used,
Test server (Cloudflare + nearby speedtest.net servers such as PTCL, Nayatel, Jazz, Zong, etc.),
Public IPv4/IPv6, ISP, ASN, location, Local IP, NAT/CGNAT status, Wi-Fi/Mobile/LAN,
a Shared vs Dedicated estimate (score out of 100, with reasons), and history.

## Option A — Build in the cloud (recommended, uses no PC disk)

1. This folder lives in the `app/` folder of the nexspeed repo.
   The workflow is in the repo root `.github/workflows/build.yml`.
2. Repo → **Actions** → "Build NexSpeed apps" → **Run workflow** (or push a tag like `v1.0.1` to also publish a Release).
3. After ~10 minutes, open the finished run → **Artifacts**:
   - `NexSpeed-Android` → install `app-arm64-v8a-release.apk` on the phone
     (use `app-armeabi-v7a-release.apk` on very old phones).
   - `NexSpeed-Windows` → unzip, run `nexspeed.exe` (keep the whole folder together).

## Option B — Build on your PC

Keep caches on L: drive (C: is nearly full):

```bat
setx PUB_CACHE L:\dev\pub-cache
setx GRADLE_USER_HOME L:\dev\gradle
:: open a NEW terminal after setx, then:
cd /d L:\projects\nexspeed
flutter create --org com.wsnex --project-name nexspeed --platforms=android,windows .
flutter pub get
flutter build apk --release --split-per-abi
flutter build windows --release
```

`flutter create .` only adds the missing platform files; it keeps `lib/` and the
Android manifest (which has the INTERNET permission). Windows builds need
Visual Studio 2022 with "Desktop development with C++" — that's why Option A is easier.

## Notes
- Ping is measured with TCP connect time (real round trip, no HTTP overhead).
- Shared/Dedicated is an estimate from symmetry, jitter, ping under load and speed stability.
  The ISP contract decides the real type. Test on LAN cable with other devices idle.
- NAT/CGNAT: if your device or router WAN IP is in 100.64.0.0 – 100.127.255.255, you are behind CGNAT
  (public IP shared with other customers).
