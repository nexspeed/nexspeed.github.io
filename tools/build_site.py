#!/usr/bin/env python3
"""Builds the NexSpeed static site (pages, sitemap, robots, manifest, icons, OG image).
Run from the repo root:  python tools/build_site.py
Change BASE when you move to a custom domain (e.g. https://nexspeed.pk)."""
import html, json, os, re, datetime, math, hashlib

BASE = "https://nexspeed.github.io"  # no trailing slash
SITE = "NexSpeed"
TODAY = datetime.date.today().isoformat()
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RELEASES = "https://github.com/nexspeed/nexspeed.github.io/releases/latest"

NAV = [("", "Speed Test"), ("ping-test/", "Ping Test"), ("my-ip/", "My IP"),
       ("guides/", "Guides"), ("faq/", "FAQ"), ("download/", "Download")]
FOOT = NAV + [("shared-vs-dedicated-internet/", "Shared vs Dedicated"), ("wifi-speed-test/", "WiFi Test"),
              ("internet-speed-test-pakistan/", "Speed Test Pakistan"), ("ptcl-speed-test/", "PTCL Speed Test")]
GROUPS = {"": "Speed test", "ping-test/": "Ping & jitter", "my-ip/": "IP address & CGNAT",
          "shared-vs-dedicated-internet/": "Shared vs dedicated", "wifi-speed-test/": "WiFi",
          "internet-speed-test-pakistan/": "Internet in Pakistan", "ptcl-speed-test/": "PTCL",
          "download/": "Apps & updates"}
GUIDES = [("guides/speed-test-results/", "Speed test results explained", "What download, upload, ping and jitter mean, and good values."),
          ("shared-vs-dedicated-internet/", "Shared vs dedicated internet", "The difference, how the score works and how to confirm with your ISP."),
          ("ping-test/", "Ping, jitter and bufferbloat", "Good ping for gaming and calls, and how to lower it."),
          ("my-ip/", "IP address, IPv6 and CGNAT", "Public vs private IP, static IP and shared public IPs."),
          ("wifi-speed-test/", "Fix slow WiFi", "2.4 vs 5 GHz, router placement and quick fixes."),
          ("internet-speed-test-pakistan/", "Internet speed in Pakistan", "Fiber, DSL and 4G, and why speed changes."),
          ("ptcl-speed-test/", "PTCL speed test guide", "Test PTCL DSL and Flash Fiber and find the cause of slow speed.")]

# --------------------------------------------------------------------- tool markup
TOOL = """<div class="off" id="off">You are offline. Connect to the internet to run a speed test.</div>
<div class="top">
  <div class="card gauge">
    <svg viewBox="0 0 300 230" aria-hidden="true">
      <defs><linearGradient id="gg" x1="0" x2="1"><stop offset="0" stop-color="#0e7490"/><stop offset="1" stop-color="#22d3ee" id="gstop"/></linearGradient></defs>
      <path id="trk" fill="none" stroke="#1d2833" stroke-width="16" stroke-linecap="round"/>
      <path id="arc" fill="none" stroke="url(#gg)" stroke-width="16" stroke-linecap="round"/>
      <g id="ticks" font-size="10" fill="#93a3b4" text-anchor="middle"></g>
    </svg>
    <div class="gv" aria-live="polite"><div class="n" id="gn">0</div><div class="u">Mbps</div><div class="ph" id="ph">Ready</div></div>
    <button id="go" type="button">Start test</button>
  </div>
  <div class="card">
    <div class="stats" aria-live="polite">
      <div class="st dl"><div class="k">Download</div><div class="v" id="vDl">—<small>Mbps</small></div></div>
      <div class="st up"><div class="k">Upload</div><div class="v" id="vUp">—<small>Mbps</small></div></div>
      <div class="st pg"><div class="k">Ping (idle)</div><div class="v" id="vPing">—<small>ms</small></div></div>
      <div class="st pg"><div class="k">Jitter</div><div class="v" id="vJit">—<small>ms</small></div></div>
      <div class="st"><div class="k">Ping under load</div><div class="v" id="vLoad">—<small>ms</small></div></div>
      <div class="st"><div class="k">Data used</div><div class="v" id="vData">—<small>MB</small></div></div>
    </div>
    <canvas class="spark" id="spark" aria-hidden="true"></canvas>
    <div class="note" id="net"></div>
  </div>
</div>
<div class="grid2">
  <div class="card">
    <h3>Connection &amp; server</h3>
    <table class="info"><tbody>
      <tr><td>Public IPv4</td><td id="iV4">…</td></tr>
      <tr><td>Public IPv6</td><td id="iV6">…</td></tr>
      <tr><td>ISP (IP owner)</td><td id="iIsp">…</td></tr>
      <tr><td>Network / upstream</td><td id="iAsn">…</td></tr>
      <tr><td>Your location</td><td id="iLoc">…</td></tr>
      <tr><td>Test server</td><td id="iSrv">…</td></tr>
      <tr><td>Server network</td><td>Cloudflare edge</td></tr>
      <tr><td>Protocol</td><td id="iProto">…</td></tr>
    </tbody></table>
  </div>
  <div class="card">
    <h3>Link type: shared or dedicated?</h3>
    <div class="verdict"><span class="badge" id="vb">Run a test</span><div class="meter"><i id="vm"></i></div></div>
    <ul id="why"><li>Dedicated lines are usually symmetric (upload ≈ download), with steady speed, low jitter and little extra delay under load.</li></ul>
    <div class="note">An estimate from your results — your ISP contract decides the real type. <a href="{rel}shared-vs-dedicated-internet/">How this works</a></div>
  </div>
</div>
<div class="card hist">
  <div class="row"><h3 style="margin:0">Your recent tests</h3><div><button class="ghost" id="copy" type="button">Copy result</button> <button class="ghost" id="clr" type="button">Clear</button></div></div>
  <table><thead><tr><th>Time</th><th>Down</th><th>Up</th><th>Ping</th><th>Jitter</th><th>Type</th></tr></thead><tbody id="hb"></tbody></table>
</div>"""

APP_CARDS = """<div class="apps">
  <a href="{rel}download/"><b>Android app</b><span>More servers (PTCL, Nayatel, Jazz, Zong…), CGNAT check, local IP — free APK</span></a>
  <a href="{rel}download/"><b>Windows app</b><span>Same tests on your PC, no browser needed — free</span></a>
</div>"""

# --------------------------------------------------------------------- page content
PAGES = [
dict(path="", tool=True, changefreq="weekly", priority="1.0",
 title="Internet Speed Test: Download, Upload, Ping | NexSpeed",
 desc="Free internet speed test. Check download and upload speed, ping, jitter, your IP and ISP, and see if your connection is shared or dedicated. No app needed.",
 h1="Internet Speed Test",
 lead="Check your download and upload speed, ping and jitter in about 25 seconds. NexSpeed also shows your public IP, your ISP and whether your line behaves like a shared or a dedicated connection.",
 body="""
<h2>More tools</h2>
<div class="apps">
  <a href="{rel}ping-test/"><b>Ping &amp; jitter test</b><span>Latency for gaming and calls</span></a>
  <a href="{rel}my-ip/"><b>What is my IP</b><span>IPv4, IPv6, ISP, network and CGNAT</span></a>
  <a href="{rel}shared-vs-dedicated-internet/"><b>Shared or dedicated?</b><span>Score your line out of 100</span></a>
  <a href="{rel}guides/"><b>Guides</b><span>Understand your results and fix slow internet</span></a>
  <a href="{rel}faq/"><b>FAQ</b><span>Answers to common questions</span></a>
  <a href="{rel}download/"><b>Download the app</b><span>Android, Windows, Mac, Linux, iPhone</span></a>
</div>
""",
 faq=[
 ("Is NexSpeed free?", "Yes. The web speed test and the Android and Windows apps are free, with no sign-up."),
 ("Why is my speed lower than my internet plan?", "Common reasons are Wi-Fi signal, other devices using the internet, an old router, a busy shared line at peak hours, or a problem on the ISP side. Test on a LAN cable with other devices idle, then compare with your plan."),
 ("What is the difference between Mbps and MB/s?", "Internet speed is sold in megabits per second (Mbps). Downloads usually show megabytes per second (MB/s). One byte is 8 bits, so 40 Mbps is about 5 MB/s."),
 ("Which server does NexSpeed use?", "The web test uses the nearest Cloudflare server, shown in the Test server row. The Android and Windows apps can also test against nearby ISP servers such as PTCL, Nayatel, Jazz and Zong."),
 ("How much data does one test use?", "It depends on your speed. A 20 Mbps line uses about 40–60 MB per test; a 100 Mbps line uses about 200–250 MB. On mobile data, keep this in mind."),
 ("Does the speed test work on mobile?", "Yes. It works in any modern browser on Android, iPhone and PC, and you can install it like an app from the browser menu."),
 ]),

dict(path="guides/speed-test-results/", tool=False, changefreq="monthly", priority="0.7", group="Speed test results",
 title="Speed Test Results Explained: Download, Upload, Ping | NexSpeed",
 desc="What download, upload, ping, jitter and ping under load mean, good values, how much speed you need, and how to get an accurate internet speed test.",
 h1="Speed Test Results Explained",
 lead="What each number in your speed test means, what good values look like, and how much speed you actually need.",
 body="""
<h2>How NexSpeed tests your internet</h2>
<p>Press <b>Start test</b> and NexSpeed runs three steps against the nearest Cloudflare server:</p>
<ol>
<li><b>Ping and jitter</b> — 20 small requests measure how fast the server answers and how much that time jumps around.</li>
<li><b>Download</b> — six parallel streams pull data for 10 seconds. The first 1.5 seconds are ignored so a slow start does not drag your result down.</li>
<li><b>Upload</b> — four parallel streams send data for 10 seconds, measured the same way.</li>
</ol>
<p>During the download, NexSpeed keeps pinging the server. The difference between idle ping and <b>ping under load</b> shows congestion on your line (often called bufferbloat).</p>
<h2>What your results mean</h2>
<div class="tscroll"><table>
<tr><th>Result</th><th>What it measures</th><th>Good value</th></tr>
<tr><td>Download</td><td>How fast data reaches you: streaming, browsing, downloads</td><td>Close to your plan speed</td></tr>
<tr><td>Upload</td><td>How fast you send data: video calls, cloud backup, CCTV, live streams</td><td>Close to your plan; equal to download on dedicated lines</td></tr>
<tr><td>Ping</td><td>Round-trip time to the server</td><td>Under 30 ms to a local server</td></tr>
<tr><td>Jitter</td><td>How much ping changes from moment to moment</td><td>Under 5 ms for calls and games</td></tr>
<tr><td>Ping under load</td><td>Ping while your line is busy</td><td>Less than 30 ms above idle ping</td></tr>
</table></div>
<h2>How much speed do you need?</h2>
<div class="tscroll"><table>
<tr><th>Use</th><th>Rough speed per user or device</th></tr>
<tr><td>Browsing, WhatsApp, email</td><td>2–5 Mbps</td></tr>
<tr><td>HD video (YouTube, Netflix)</td><td>5–8 Mbps</td></tr>
<tr><td>4K video</td><td>15–25 Mbps</td></tr>
<tr><td>Video calls (Zoom, Meet, Teams)</td><td>3–5 Mbps down and up</td></tr>
<tr><td>Online gaming</td><td>5 Mbps is enough — low ping and jitter matter more</td></tr>
<tr><td>Home office with several people</td><td>25–50 Mbps, with good upload</td></tr>
</table></div>
<p>Add these up for everyone using the internet at the same time.</p>
<h2>Tips for an accurate result</h2>
<ul>
<li>Use a LAN cable if you can. Wi-Fi often hides your real line speed — try our <a href="{rel}wifi-speed-test/">WiFi speed test guide</a>.</li>
<li>Pause downloads, updates, CCTV uploads and streaming on other devices.</li>
<li>Run two or three tests at different times of day. A line that slows down every evening is usually shared and busy.</li>
<li>Mbps (megabits) is not MB/s (megabytes). Divide Mbps by 8 to get MB/s: 40 Mbps ≈ 5 MB/s.</li>
</ul>
<p><a href="{rel}">Run the speed test →</a></p>
""",
 faq=[]),

dict(path="ping-test/", tool=True, changefreq="monthly", priority="0.8",
 title="Ping Test & Jitter Test Online – Check Latency | NexSpeed",
 desc="Free online ping test. Measure ping, jitter and ping under load (bufferbloat) for gaming, Zoom and calls. See what good ping values are and how to lower ping.",
 h1="Ping Test & Jitter Test",
 lead="Measure your ping (latency), jitter and ping under load. These numbers decide how smooth online games, video calls and voice calls feel — often more than raw download speed.",
 body="""
<h2>Ping, jitter and ping under load</h2>
<p><b>Ping</b> is the time a small message takes to reach a server and come back, in milliseconds (ms). <b>Jitter</b> is how much that time changes between messages. <b>Ping under load</b> is ping measured while your connection is busy downloading. If it jumps far above idle ping, your router or ISP is queueing traffic — this is called <b>bufferbloat</b>, and it causes lag in games and broken voice on calls when someone else is downloading.</p>
<h2>What is a good ping?</h2>
<div class="tscroll"><table>
<tr><th>Ping</th><th>Experience</th></tr>
<tr><td>Under 20 ms</td><td>Excellent — competitive gaming, fast browsing</td></tr>
<tr><td>20–50 ms</td><td>Good for nearly everything</td></tr>
<tr><td>50–100 ms</td><td>Fine for calls and streaming; noticeable in fast games</td></tr>
<tr><td>Over 100 ms</td><td>Laggy games, delayed calls</td></tr>
</table></div>
<p>For jitter, under 5 ms is very good, 5–15 ms is usable, and above 30 ms often causes robotic voice and video freezes.</p>
<h2>How to lower ping and jitter</h2>
<ul>
<li>Use a LAN cable instead of Wi-Fi. Wi-Fi adds delay and jitter, especially on 2.4 GHz.</li>
<li>Stop downloads, cloud backups and streaming on other devices while gaming or on calls.</li>
<li>Enable QoS or SQM on your router if it has it — it fixes most bufferbloat.</li>
<li>Choose game servers in your region (Middle East or Asia servers are usually closest to Pakistan).</li>
<li>Restart your router and ONT; check that cables and fiber patch cords are not damaged.</li>
<li>If ping is high at all times, ask your ISP — it may be a routing problem on their side.</li>
</ul>
<p>Want to see your full download and upload too? Use the <a href="{rel}">internet speed test</a>.</p>
""",
 faq=[
 ("What is a good ping for gaming?", "Under 50 ms is good for most games, and under 20 ms is excellent for fast shooters. Stable jitter under 5 ms matters as much as the ping number."),
 ("What causes high jitter?", "Wi-Fi interference, a busy shared line, other devices downloading, or congestion at the ISP. Test on a LAN cable with other devices idle to find the cause."),
 ("Why is ping under load much higher than idle ping?", "Your router or ISP is holding too much data in a queue while the line is busy (bufferbloat). Turning on QoS or SQM on the router usually fixes it."),
 ("Is ping the same as speed?", "No. Speed (Mbps) is how much data moves per second. Ping is how quickly a single message gets a reply. A fast line can still have high ping."),
 ]),

dict(path="my-ip/", tool=True, changefreq="monthly", priority="0.8",
 title="What Is My IP Address? IPv4, IPv6, ISP & ASN | NexSpeed",
 desc="See your public IP address (IPv4 and IPv6), ISP, ASN and approximate location instantly. Learn about static vs dynamic IP and CGNAT (shared public IP).",
 h1="What Is My IP Address?",
 lead="Your public IPv4 and IPv6 address, internet provider (ISP), ASN and approximate location appear below as soon as the page loads — no need to run the speed test.",
 body="""
<h2>Public IP, private IP and ISP</h2>
<p>Your <b>public IP</b> is the address websites see when you connect. It belongs to your internet provider and is shared by every device behind your router. Your <b>private (local) IP</b>, such as 192.168.1.5, only exists inside your home or office network. The <b>ASN</b> (Autonomous System Number) identifies the network your ISP runs on the internet.</p>
<h2>IPv4 and IPv6</h2>
<p>IPv4 addresses look like <code>203.0.113.25</code>. IPv6 addresses are longer, like <code>2400:adc1:1234::1</code>. If NexSpeed shows "Not available" for IPv6, your ISP or router has not enabled IPv6 — everything still works over IPv4.</p>
<h2>Static vs dynamic IP</h2>
<p>Most home connections get a <b>dynamic</b> IP that can change when the router restarts. A <b>static</b> IP stays the same and is needed to host servers, access CCTV/DVR from outside, or run remote desktop without a relay. Dedicated business lines usually include one or more static IPs.</p>
<h2>What is CGNAT?</h2>
<p>Because IPv4 addresses ran out, many ISPs put several customers behind one public IP. This is <b>Carrier-Grade NAT (CGNAT)</b>. A sign of it: your router's WAN IP is in the range <code>100.64.0.0 – 100.127.255.255</code> or another private range, and it does not match the public IP shown here. Under CGNAT, port forwarding does not work. The <a href="{rel}download/">NexSpeed app</a> checks for CGNAT automatically on the device.</p>
<h2>Why is my IP location wrong?</h2>
<p>IP location comes from databases that map address blocks to cities. ISPs often register large blocks in their head-office city, so your location may show Lahore, Karachi or Islamabad even if you are elsewhere. It never shows your exact address.</p>
""",
 faq=[
 ("How do I find my public IP address?", "Open this page. Your public IPv4 and IPv6 addresses are shown in the Connection & server box as soon as it loads."),
 ("Can someone find my home address from my IP?", "No. An IP address only shows an approximate area, usually the ISP's city. Only your ISP can link an IP to a customer account."),
 ("How do I get a static IP?", "Ask your ISP for a static IP package. It usually costs extra per month and is common with business or dedicated internet plans."),
 ("How do I know if I am behind CGNAT?", "Check your router's WAN IP. If it starts with 100.64 to 100.127, or 10.x, or does not match the public IP shown here, you are behind CGNAT."),
 ]),

dict(path="shared-vs-dedicated-internet/", tool=True, changefreq="monthly", priority="0.8",
 title="Shared vs Dedicated Internet: Test Your Line | NexSpeed",
 desc="Is your internet shared or dedicated? Get a score out of 100 from symmetry, jitter, ping under load and stability, and learn how shared and dedicated lines differ.",
 h1="Shared vs Dedicated Internet Test",
 lead="Run the test to get a score out of 100 that shows whether your connection behaves like a shared broadband line or a dedicated internet line — with the reasons behind it.",
 body="""
<h2>What is the difference?</h2>
<p>A <b>shared</b> connection (most home fiber/GPON, DSL, cable and 4G plans) splits the ISP's capacity between many customers. The ratio of customers to capacity is called the <b>contention ratio</b>. When many people use it at once — usually in the evening — everyone slows down.</p>
<p>A <b>dedicated</b> connection (often sold as DIA, leased line or "1:1") reserves the full bandwidth for you alone, usually with equal upload and download, a static IP and a service agreement (SLA).</p>
<div class="tscroll"><table>
<tr><th></th><th>Shared</th><th>Dedicated</th></tr>
<tr><td>Bandwidth</td><td>Up to the plan speed, varies with load</td><td>Guaranteed (CIR)</td></tr>
<tr><td>Upload vs download</td><td>Upload usually much lower</td><td>Usually equal (symmetric)</td></tr>
<tr><td>Peak-hour slowdown</td><td>Common</td><td>Rare</td></tr>
<tr><td>Static IP</td><td>Extra or not available; CGNAT common</td><td>Included</td></tr>
<tr><td>SLA / uptime guarantee</td><td>No</td><td>Yes</td></tr>
<tr><td>Price</td><td>Low</td><td>Several times higher per Mbps</td></tr>
</table></div>
<h2>How the NexSpeed score works</h2>
<ul>
<li><b>Symmetry (35 points)</b> — upload at 80% or more of download scores fully.</li>
<li><b>Jitter (20 points)</b> — under 2 ms scores fully; above 6 ms scores nothing.</li>
<li><b>Ping under load (20 points)</b> — less than 15 ms above idle ping scores fully.</li>
<li><b>Stability (25 points)</b> — how steady the speed stayed during the 10-second tests.</li>
</ul>
<p>70+ means "likely dedicated", 40–69 "mixed / semi-dedicated", under 40 "likely shared". It is an estimate: a quiet shared line at 3 a.m. can look dedicated, and Wi-Fi can make a dedicated line look shared. For a fair result, test on a LAN cable at peak time (8–11 p.m.) and again in the morning.</p>
<h2>How to confirm with your ISP</h2>
<ul>
<li>Ask for the <b>CIR</b> (committed information rate) and contention ratio in writing.</li>
<li>Ask whether the plan includes an SLA and a static IP.</li>
<li>Compare evening and morning results over a few days. A dedicated line should hardly change.</li>
</ul>
""",
 faq=[
 ("How can I check if my internet is shared or dedicated?", "Run the NexSpeed test on a LAN cable at peak hours. Equal upload and download, low jitter, little extra ping under load and a steady speed point to a dedicated line. Confirm the CIR and SLA with your ISP."),
 ("Is fiber internet dedicated?", "Not always. Most home fiber (FTTH/GPON) is shared between many users on the same PON port. Dedicated fiber is a separate business product."),
 ("What is a contention ratio?", "It is how many customers share the same bandwidth. A 1:8 ratio means up to eight customers share the capacity sold to each. Dedicated lines are 1:1."),
 ("Why is my upload so much lower than download?", "Most shared home plans are asymmetric by design. Dedicated lines are normally symmetric, with equal upload and download."),
 ]),

dict(path="wifi-speed-test/", tool=True, changefreq="monthly", priority="0.7",
 title="WiFi Speed Test – Check Your Wi-Fi Speed | NexSpeed",
 desc="Test your WiFi speed and compare it with a LAN cable. Learn why Wi-Fi is slower, 2.4 GHz vs 5 GHz, and simple fixes to boost your WiFi speed at home or office.",
 h1="WiFi Speed Test",
 lead="Test the speed you actually get over Wi-Fi, then compare it with a LAN cable test to see whether the problem is your Wi-Fi or your internet line.",
 body="""
<h2>How to test your Wi-Fi properly</h2>
<ol>
<li>Run the test on your phone or laptop near the router.</li>
<li>Run it again in the room where speed is bad.</li>
<li>Connect a laptop to the router with a LAN cable and test once more.</li>
</ol>
<p>If the cable result is good but Wi-Fi is slow, your line is fine — the Wi-Fi needs work. If the cable result is also slow, contact your ISP.</p>
<h2>2.4 GHz vs 5 GHz</h2>
<p><b>2.4 GHz</b> reaches further and passes walls better, but is slower and crowded by neighbours' routers. <b>5 GHz</b> is much faster and less crowded but weaker through walls. Use 5 GHz near the router and for TVs and laptops; keep 2.4 GHz for far rooms and smart devices.</p>
<h2>Quick fixes for slow Wi-Fi</h2>
<ul>
<li>Place the router high, in the middle of the house, away from metal and water tanks.</li>
<li>Change the Wi-Fi channel (1, 6 or 11 on 2.4 GHz) to avoid neighbours.</li>
<li>Use 20/40 MHz on 2.4 GHz and 80 MHz on 5 GHz.</li>
<li>Restart the router weekly and keep its firmware updated.</li>
<li>For large houses use a mesh system or access points over LAN cable instead of cheap repeaters.</li>
<li>Remove unknown devices and change the Wi-Fi password if people are using it without permission.</li>
</ul>
<p>Lag in games or calls on Wi-Fi? Check jitter with the <a href="{rel}ping-test/">ping test</a>.</p>
""",
 faq=[
 ("Why is my WiFi slower than my internet plan?", "Distance, walls, interference from neighbours' networks and older devices all reduce Wi-Fi speed. Test with a LAN cable to see your real line speed."),
 ("Is 5 GHz WiFi faster than 2.4 GHz?", "Yes, usually much faster at short range. 2.4 GHz reaches further but is slower and more crowded."),
 ("Does the speed test measure WiFi or internet speed?", "It measures the whole path from your device to the server. On Wi-Fi, a weak signal can be the slowest part — compare with a cable test to tell them apart."),
 ]),

dict(path="internet-speed-test-pakistan/", tool=True, changefreq="monthly", priority="0.8",
 title="Internet Speed Test Pakistan – Fiber, DSL & 4G | NexSpeed",
 desc="Free internet speed test for Pakistan on fiber, DSL and 4G — PTCL, Nayatel, StormFiber, Jazz, Zong, Telenor, Ufone and local ISPs. Results in 25 seconds.",
 h1="Internet Speed Test Pakistan",
 lead="Check your internet speed from anywhere in Pakistan on fiber, DSL, wireless or 4G. NexSpeed uses the nearest Cloudflare server — often in Karachi, Lahore or Islamabad — so you see your real local speed.",
 body="""
<h2>Works with every ISP and network</h2>
<p>NexSpeed works on any connection: PTCL (DSL and Flash Fiber), Nayatel, StormFiber, Transworld, Jazz, Zong, Telenor, Ufone and local cable and fiber (FTTH) providers in cities and towns. The test server row shows which city your traffic was tested in.</p>
<p>The <a href="{rel}download/">NexSpeed Android and Windows apps</a> can also test against servers hosted inside ISP networks in Pakistan, which shows local network speed separately from international speed.</p>
<h2>Why speed can differ in Pakistan</h2>
<ul>
<li><b>International bandwidth</b> — most websites are hosted abroad and reach Pakistan through a few submarine cables. Cable faults or congestion can slow international sites while local tests stay fast.</li>
<li><b>Peak hours</b> — on shared plans, evenings (around 8–11 p.m.) are often the slowest.</li>
<li><b>Power cuts</b> — if the ONT, router or the ISP's local equipment goes off during load shedding, connections drop. Putting the router and ONT on a UPS helps.</li>
<li><b>Wi-Fi</b> — thick brick and concrete walls weaken Wi-Fi a lot. See the <a href="{rel}wifi-speed-test/">WiFi guide</a>.</li>
</ul>
<h2>Fiber, DSL or 4G?</h2>
<div class="tscroll"><table>
<tr><th>Type</th><th>Typical strength</th><th>Typical weakness</th></tr>
<tr><td>Fiber (FTTH/GPON)</td><td>High speed, low ping</td><td>Shared PON — can slow at peak hours</td></tr>
<tr><td>DSL (copper phone line)</td><td>Widely available</td><td>Speed drops with distance from the exchange and line noise</td></tr>
<tr><td>4G / mobile data</td><td>Works anywhere with signal</td><td>Speed changes with tower load and signal; data limits</td></tr>
<tr><td>Dedicated / leased line</td><td>Guaranteed, symmetric speed</td><td>Higher price</td></tr>
</table></div>
<p>Not sure which you have? Run the <a href="{rel}shared-vs-dedicated-internet/">shared vs dedicated test</a>.</p>
""",
 faq=[
 ("Which is the best internet speed test in Pakistan?", "Use a test that picks a nearby server, measures both download and upload, and shows ping and jitter. NexSpeed does this for free on web, Android and Windows."),
 ("Why do local sites load fast but YouTube or international sites are slow?", "International traffic goes through submarine cables and the ISP's international links. If those are congested or faulty, international sites slow down while local speed stays normal."),
 ("What is a good internet speed in Pakistan for a home?", "For a family streaming HD video and using video calls, 15–25 Mbps works well. For several people working from home or 4K streaming, 50 Mbps or more is better."),
 ]),

dict(path="ptcl-speed-test/", tool=True, changefreq="monthly", priority="0.7",
 title="PTCL Speed Test – Broadband & Flash Fiber | NexSpeed",
 desc="Free PTCL speed test. Check your PTCL broadband (DSL) or Flash Fiber download, upload, ping and jitter, and find out why your PTCL internet may be slow.",
 h1="PTCL Speed Test",
 lead="Check the real speed of your PTCL broadband (DSL) or Flash Fiber connection: download, upload, ping and jitter. NexSpeed is independent and not affiliated with PTCL.",
 body="""
<h2>How to test PTCL speed correctly</h2>
<ol>
<li>Connect a laptop or PC to the PTCL modem/router with a LAN cable.</li>
<li>Turn off Wi-Fi on other devices or stop their downloads.</li>
<li>Press <b>Start test</b>. Repeat in the evening and in the morning.</li>
<li>Compare the download result with the speed of your PTCL package.</li>
</ol>
<h2>Why PTCL internet can be slow</h2>
<ul>
<li><b>DSL line quality</b> — on copper lines, speed falls with distance from the exchange, old wiring, loose joints and noise on the phone line. A DSL filter (splitter) on every phone set helps.</li>
<li><b>Modem sync rate</b> — open the modem page (often 192.168.10.1 or 192.168.1.1) and check the downstream sync rate. If it is below your package, the line is the problem.</li>
<li><b>Flash Fiber</b> — check that the fiber cable is not sharply bent and the ONT shows no red LOS light.</li>
<li><b>Wi-Fi</b> — PTCL modems' Wi-Fi range is limited; test on cable first.</li>
<li><b>Peak hours</b> — slower evenings point to congestion.</li>
</ul>
<h2>When to complain</h2>
<p>If speed is far below your package on a LAN cable, at different times, over several days, contact PTCL customer support (1218) with your test results. Use <b>Copy result</b> under the test to paste the numbers into a message.</p>
""",
 faq=[
 ("How can I check my PTCL internet speed?", "Connect to your PTCL router with a LAN cable, close other downloads and press Start test on this page. Compare the download result with your package speed."),
 ("Why is my PTCL DSL slower than my package?", "DSL speed depends on line distance and quality. Check the modem's downstream sync rate; if it is below your package, ask PTCL to check the line."),
 ("Is NexSpeed an official PTCL tool?", "No. NexSpeed is an independent speed test by WSNex and is not affiliated with PTCL."),
 ]),

dict(path="download/", tool=False, changefreq="monthly", priority="0.7",
 title="NexSpeed App – Android, Windows, Mac, Linux & iPhone",
 desc="Free NexSpeed speed test app for Android (APK), Windows, macOS, Linux and iPhone. Test nearby ISP servers, ping, jitter, IP, CGNAT and shared vs dedicated.",
 h1="Download the NexSpeed App",
 lead="Free speed test apps for Android, Windows, macOS, Linux and iPhone. They do everything the website does, plus a few things a browser cannot.",
 body="""
<div class="apps">
  <a href="{releases}/download/app-arm64-v8a-release.apk"><b>Android APK (most phones)</b><span>arm64 — Android 5.0 and newer</span></a>
  <a href="{releases}/download/app-armeabi-v7a-release.apk"><b>Android APK (older phones)</b><span>armeabi-v7a — 32-bit phones</span></a>
  <a href="{releases}/download/NexSpeed-Setup.exe"><b>Windows installer</b><span>Windows 10 / 11, 64-bit — installs NexSpeed with a Start menu shortcut</span></a>
  <a href="{releases}/download/NexSpeed-Windows.zip"><b>Windows portable</b><span>No install — unzip and run nexspeed.exe</span></a>
  <a href="{releases}/download/NexSpeed-macOS.dmg"><b>macOS (.dmg)</b><span>Open the DMG and drag NexSpeed to Applications</span></a>
  <a href="{releases}/download/NexSpeed-Linux-x64.deb"><b>Linux (.deb)</b><span>Ubuntu, Debian, Mint — 64-bit</span></a>
  <a href="{releases}/download/NexSpeed-Linux-x64.tar.gz"><b>Linux (.tar.gz)</b><span>Any 64-bit distro — extract and run ./nexspeed</span></a>
  <a href="{releases}/download/NexSpeed-iOS-unsigned.ipa"><b>iPhone / iPad (.ipa)</b><span>For sideloading with AltStore or Sideloadly</span></a>
</div>
<p class="note">All files are on the <a href="{releases}">GitHub releases page</a>.</p>
<h2>What the app adds</h2>
<ul>
<li><b>More test servers</b> — nearby speedtest.net servers inside ISP networks (for example PTCL, Nayatel, Jazz, Zong), picked automatically by lowest ping, or choose your own.</li>
<li><b>Accurate ping</b> — measured with direct TCP connections, with no browser overhead.</li>
<li><b>CGNAT check</b> — tells you if your public IP is shared with other customers.</li>
<li><b>Local IP and network type</b> — Wi-Fi, mobile data or LAN.</li>
<li>Download, upload, jitter, ping under load, shared vs dedicated score and test history.</li>
<li><b>Automatic updates</b> — when a new version is released, the app shows an Update button and installs it in one tap.</li>
</ul>
<h2>How to install the Android APK</h2>
<ol>
<li>Tap the APK link above on your phone and download it.</li>
<li>Open the file. If asked, allow "Install unknown apps" for your browser or file manager.</li>
<li>Tap <b>Install</b>, then open NexSpeed.</li>
</ol>
<h2>Install on Mac, Linux and iPhone</h2>
<ul>
<li><b>macOS:</b> open the DMG and drag NexSpeed into Applications. The first time, right-click the app and choose <b>Open</b>, because the app is not yet notarized by Apple.</li>
<li><b>Linux (.deb):</b> double-click the file, or run <code>sudo apt install ./NexSpeed-Linux-x64.deb</code>.</li>
<li><b>iPhone / iPad:</b> Apple only allows apps from the App Store or sideloading. Install the IPA with AltStore or Sideloadly using your Apple ID — or simply add the website to your Home Screen from Safari (Share → Add to Home Screen).</li>
</ul>
<h2>Install the website as an app</h2>
<p>On Android Chrome, open the <a href="{rel}">speed test</a> and choose <b>Add to Home screen</b>. On PC Chrome or Edge, click the install icon in the address bar. The website app opens without browser bars.</p>
""",
 faq=[
 ("Is the NexSpeed app free?", "Yes, both the Android and Windows apps are free with no ads or sign-up."),
 ("Is the APK safe?", "The app is built automatically from its public source code on GitHub. Android may warn about apps from outside the Play Store; that is normal for direct APK downloads."),
 ("How do I update the app?", "Open NexSpeed. When a new version is out, an Update button appears at the top. Tap it and confirm the install. You can also tap Check for updates at the bottom of the app."),
 ("Does the app work offline?", "The app opens without internet, but a speed test always needs an internet connection."),
 ]),
]

PAGES += [
dict(path="guides/", tool=False, changefreq="monthly", priority="0.7", faq=[],
 title="Internet Guides: Speed, Ping, WiFi, IP & More | NexSpeed",
 desc="Simple guides to understand your internet: speed test results, ping and jitter, shared vs dedicated lines, WiFi, IP addresses and CGNAT, PTCL and Pakistan.",
 h1="Guides",
 lead="Short, practical guides to understand your connection and fix slow internet.",
 body='<div class="apps">' + "".join(f'<a href="{{rel}}{h}"><b>{t}</b><span>{d}</span></a>' for h, t, d in GUIDES) + '</div>'),
dict(path="faq/", tool=False, faqpage=True, changefreq="monthly", priority="0.6", faq=[],
 title="FAQ – Internet Speed Test Questions | NexSpeed",
 desc="Answers about internet speed tests, ping and jitter, IP addresses and CGNAT, shared vs dedicated lines, WiFi, PTCL and the NexSpeed apps.",
 h1="Frequently Asked Questions",
 lead="Tap a question to see the answer.",
 body=""),
]

# --------------------------------------------------------------------- templates
def ver(rel_path):
    with open(os.path.join(ROOT, rel_path), "rb") as f:
        return hashlib.md5(f.read()).hexdigest()[:8]

def esc(s): return html.escape(s, quote=True)
def strip(s): return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", s)).strip()

def jsonld(p):
    url = f"{BASE}/{p['path']}"
    g = []
    if p["path"] == "":
        g.append({"@type": "WebSite", "@id": BASE + "/#website", "url": BASE + "/", "name": SITE,
                  "publisher": {"@id": BASE + "/#org"}, "inLanguage": "en"})
        g.append({"@type": "Organization", "@id": BASE + "/#org", "name": "WSNex", "url": "https://wsnex.github.io/",
                  "logo": BASE + "/assets/icon-512.png"})
    if p["tool"]:
        g.append({"@type": "WebApplication", "name": f"{SITE} – {p['h1']}", "url": url,
                  "applicationCategory": "UtilitiesApplication", "operatingSystem": "Any (web browser)",
                  "browserRequirements": "Requires JavaScript", "isAccessibleForFree": True,
                  "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
                  "description": p["desc"], "author": {"@type": "Organization", "name": "WSNex"}})
    if p["path"] == "download/":
        g.append({"@type": "SoftwareApplication", "name": SITE, "applicationCategory": "UtilitiesApplication",
                  "operatingSystem": "Android, Windows, macOS, Linux, iOS", "downloadUrl": RELEASES, "isAccessibleForFree": True,
                  "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
                  "author": {"@type": "Organization", "name": "WSNex"}})
    if p.get("faqpage"):
        g.append({"@type": "FAQPage", "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}}
            for pg in PAGES for q, a in pg["faq"]]})
    if p["path"]:
        g.append({"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": "Speed Test", "item": BASE + "/"},
            {"@type": "ListItem", "position": 2, "name": p["h1"], "item": url}]})
    return json.dumps({"@context": "https://schema.org", "@graph": g}, ensure_ascii=False).replace("</", "<\\/")

def page(p):
    rel = "../" * p["path"].count("/")
    url = f"{BASE}/{p['path']}"
    cur = ' aria-current="page"'
    nav = "".join(f'<li><a href="{rel}{h}"{cur if h == p["path"] else ""}>{esc(t)}</a></li>' for h, t in NAV)
    foot = "".join(f'<a href="{rel}{h}">{esc(t)}</a>' for h, t in FOOT)
    mid = f'<a href="{rel}guides/">Guides</a> › ' if p["path"].startswith("guides/") and p["path"] != "guides/" else ""
    crumbs = "" if not p["path"] else f'<nav class="crumbs" aria-label="Breadcrumb"><a href="{rel}">Speed Test</a> › {mid}{esc(p["h1"])}</nav>'
    faq = ""
    if p.get("faqpage"):
        faq = '<ul class="links">' + "".join(
            f'<li><a href="#{re.sub("[^a-z]+", "-", GROUPS[pg["path"]].lower()).strip("-")}">{esc(GROUPS[pg["path"]])}</a></li>'
            for pg in PAGES if pg["faq"] and pg["path"] in GROUPS) + '</ul>'
        for pg in PAGES:
            if pg["faq"]:
                faq += f'<h2 id="{re.sub("[^a-z]+", "-", GROUPS.get(pg["path"], "x").lower()).strip("-")}">{esc(GROUPS.get(pg["path"], pg["h1"]))}</h2>' + "".join(
                    f"<details><summary>{esc(q)}</summary><p>{esc(a)}</p></details>" for q, a in pg["faq"])
    elif p["path"] not in ("faq/",) and p.get("tool") is not None and p["h1"] != "Page not found":
        faq = f'<p class="note">Have a question? See the <a href="{rel}faq/">FAQ</a>.</p>'
    tool = TOOL.replace("{rel}", rel) if p["tool"] else ""
    apps = APP_CARDS.replace("{rel}", rel) if p["tool"] and p["path"] != "" else ""
    body = p["body"].replace("{rel}", rel).replace("{releases}", RELEASES)
    script = f'<script src="{rel}assets/nexspeed.js?v={ver("assets/nexspeed.js")}" defer></script>'
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{esc(p['title'])}</title>
<meta name="description" content="{esc(p['desc'])}">
<link rel="canonical" href="{url}">
<meta name="robots" content="index,follow,max-image-preview:large,max-snippet:-1">
<meta name="author" content="WSNex">
<meta name="theme-color" content="#0a0e13">
<meta name="color-scheme" content="dark">
<meta property="og:type" content="website">
<meta property="og:site_name" content="{SITE}">
<meta property="og:title" content="{esc(p['title'])}">
<meta property="og:description" content="{esc(p['desc'])}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{BASE}/assets/og.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="NexSpeed internet speed test">
<meta property="og:locale" content="en_US">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{esc(p['title'])}">
<meta name="twitter:description" content="{esc(p['desc'])}">
<meta name="twitter:image" content="{BASE}/assets/og.png">
<link rel="icon" href="{rel}favicon.svg" type="image/svg+xml">
<link rel="icon" href="{rel}assets/icon-32.png" sizes="32x32" type="image/png">
<link rel="apple-touch-icon" href="{rel}assets/apple-touch-icon.png">
<link rel="manifest" href="{rel}manifest.webmanifest">
<link rel="preconnect" href="https://speed.cloudflare.com" crossorigin>
<link rel="stylesheet" href="{rel}assets/nexspeed.css?v={ver("assets/nexspeed.css")}">
<script type="application/ld+json">{jsonld(p)}</script>
</head>
<body>
<header class="nav"><div class="wrap"><a class="logo" href="{rel}">Nex<b>Speed</b></a><nav aria-label="Main"><ul>{nav}</ul></nav></div></header>
<main class="wrap">
{crumbs}
<section class="hero"><h1>{esc(p['h1'])}</h1><p class="lead">{esc(p['lead'])}</p></section>
{tool}
<article class="content">
{body}
{apps}
{faq}
</article>
</main>
<footer><div class="wrap"><nav aria-label="Footer">{foot}</nav>
<div>© {datetime.date.today().year} <a href="https://wsnex.github.io/">WSNex</a> software house · NexSpeed is independent and not affiliated with any ISP. Test servers by Cloudflare; IP data from Cloudflare, ipify and ipwho.is.</div></div></footer>
{script}
</body>
</html>
"""

def write(rel_path, text, mode="w"):
    full = os.path.join(ROOT, rel_path)
    os.makedirs(os.path.dirname(full) or ".", exist_ok=True)
    with open(full, mode, encoding=None if "b" in mode else "utf-8") as f:
        f.write(text)

# --------------------------------------------------------------------- images
def images():
    from PIL import Image, ImageDraw, ImageFont
    fdir = "/usr/share/fonts/truetype/google-fonts/"
    def font(sz):
        for n in ("Poppins-Bold.ttf",):
            try: return ImageFont.truetype(fdir + n, sz)
            except OSError: pass
        return ImageFont.load_default()
    BG, LINE, DL, UP, INK, MUT = (10, 14, 19), (29, 40, 51), (34, 211, 238), (163, 230, 53), (232, 238, 244), (147, 163, 180)

    def gauge(d, cx, cy, r, w, frac):
        box = [cx - r, cy - r, cx + r, cy + r]
        d.arc(box, 135, 405, fill=LINE, width=w)
        d.arc(box, 135, 135 + 270 * frac, fill=DL, width=w)
        for a in (135, 135 + 270 * frac):  # round caps
            x = cx + (r - w / 2) * math.cos(math.radians(a)); y = cy + (r - w / 2) * math.sin(math.radians(a))
            d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=LINE if a == 135 and frac == 0 else DL)

    def icon(size, pad=0.0):
        s = size * 4
        im = Image.new("RGB", (s, s), BG); d = ImageDraw.Draw(im)
        r = int(s * (0.36 - pad / 2)); w = int(s * 0.1 * (1 - pad))
        gauge(d, s // 2, int(s * 0.56), r, w, 0.68)
        # needle dot
        cx, cy = s // 2, int(s * 0.56); a = math.radians(135 + 270 * 0.68)
        d.line([cx, cy, cx + (r * 0.55) * math.cos(a), cy + (r * 0.55) * math.sin(a)], fill=INK, width=int(w * 0.45))
        d.ellipse([cx - w * 0.5, cy - w * 0.5, cx + w * 0.5, cy + w * 0.5], fill=INK)
        return im.resize((size, size), Image.LANCZOS)

    icon(512).save(os.path.join(ROOT, "assets/icon-512.png"))
    icon(192).save(os.path.join(ROOT, "assets/icon-192.png"))
    icon(512, pad=0.2).save(os.path.join(ROOT, "assets/icon-maskable-512.png"))
    icon(180).save(os.path.join(ROOT, "assets/apple-touch-icon.png"))
    icon(32).save(os.path.join(ROOT, "assets/icon-32.png"))

    W, H = 1200, 630
    im = Image.new("RGB", (W * 2, H * 2), BG); d = ImageDraw.Draw(im)
    gauge(d, 1720, 700, 380, 64, 0.72)
    d.text((1720, 640), "87.4", font=font(170), fill=INK, anchor="mm")
    d.text((1720, 770), "Mbps", font=font(56), fill=MUT, anchor="mm")
    d.text((120, 300), "Nex", font=font(150), fill=INK)
    d.text((120 + d.textlength("Nex", font=font(150)), 300), "Speed", font=font(150), fill=DL)
    d.text((124, 520), "Internet speed test", font=font(74), fill=INK)
    y = 680
    for t, c in (("Download · Upload · Ping · Jitter", MUT), ("IP & ISP · Shared vs Dedicated", MUT)):
        d.text((124, y), t, font=font(48), fill=c); y += 80
    d.text((124, 1080), "Free · Web, Android & Windows · by WSNex", font=font(42), fill=UP)
    im.resize((W, H), Image.LANCZOS).save(os.path.join(ROOT, "assets/og.png"), optimize=True)

FAVICON = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="#0a0e13"/><path d="M15.7 46.3A23 23 0 1 1 48.3 46.3" fill="none" stroke="#1d2833" stroke-width="7" stroke-linecap="round"/><path d="M15.7 46.3A23 23 0 0 1 50.6 23.5" fill="none" stroke="#22d3ee" stroke-width="7" stroke-linecap="round"/><path d="M32 36 L44 27" stroke="#e8eef4" stroke-width="4" stroke-linecap="round"/><circle cx="32" cy="36" r="4" fill="#e8eef4"/></svg>
"""

SW = """// NexSpeed service worker: offline shell. Speed tests always need the network.
const C='nexspeed-v2';
const SHELL=['./','assets/nexspeed.css','assets/nexspeed.js','favicon.svg','assets/icon-192.png','manifest.webmanifest'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(C).then(c=>c.addAll(SHELL)).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!==C).map(x=>caches.delete(x)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{
  const u=new URL(e.request.url);
  if(e.request.method!=='GET'||u.origin!==location.origin)return; // never cache test traffic
  e.respondWith(fetch(e.request).then(r=>{const cp=r.clone();caches.open(C).then(c=>c.put(e.request,cp));return r}).catch(()=>caches.match(e.request).then(r=>r||caches.match('./'))));
});
"""

def main():
    for p in PAGES:
        write(os.path.join(p["path"], "index.html"), page(p))
    # 404
    nf = dict(path="", tool=False, faq=[], title="Page not found | NexSpeed", desc="This page does not exist.",
              h1="Page not found", lead="This page does not exist. Try the speed test instead.",
              body='<p><a href="{rel}">Go to the internet speed test →</a></p>')
    html404 = page(nf).replace('<meta name="robots" content="index,follow,max-image-preview:large,max-snippet:-1">',
                               '<meta name="robots" content="noindex">')
    # 404 is served at any depth: use absolute paths
    html404 = html404.replace('href="assets/', f'href="{BASE}/assets/').replace('src="assets/', f'src="{BASE}/assets/') \
        .replace('href="favicon.svg"', f'href="{BASE}/favicon.svg"').replace('href="manifest.webmanifest"', f'href="{BASE}/manifest.webmanifest"')
    html404 = re.sub(r'href="(?!https?:|#)([^"]*)"', lambda m: f'href="{BASE}/{m.group(1)}"', html404)
    write("404.html", html404)

    sm = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for p in PAGES:
        sm.append(f"  <url><loc>{BASE}/{p['path']}</loc><lastmod>{TODAY}</lastmod>"
                  f"<changefreq>{p['changefreq']}</changefreq><priority>{p['priority']}</priority></url>")
    sm.append("</urlset>")
    write("sitemap.xml", "\n".join(sm) + "\n")
    write("robots.txt", f"User-agent: *\nAllow: /\nDisallow: /app/\nDisallow: /tools/\n\nSitemap: {BASE}/sitemap.xml\n")
    write("manifest.webmanifest", json.dumps({
        "name": "NexSpeed – Internet Speed Test", "short_name": "NexSpeed",
        "description": "Download, upload, ping, jitter, IP and shared vs dedicated check.",
        "start_url": "./", "scope": "./", "display": "standalone",
        "background_color": "#0a0e13", "theme_color": "#0a0e13",
        "icons": [{"src": "assets/icon-192.png", "sizes": "192x192", "type": "image/png"},
                  {"src": "assets/icon-512.png", "sizes": "512x512", "type": "image/png"},
                  {"src": "assets/icon-maskable-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable"}]},
        indent=2) + "\n")
    write("sw.js", SW)
    write("favicon.svg", FAVICON)
    write(".nojekyll", "")
    images()
    print("Built", len(PAGES), "pages for", BASE)

if __name__ == "__main__":
    main()
