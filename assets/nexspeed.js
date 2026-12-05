/* NexSpeed by WSNex — browser speed test (Cloudflare edge). */
(function(){
const BASE=new URL('../',document.currentScript.src).href;
if('serviceWorker' in navigator){addEventListener('load',()=>navigator.serviceWorker.register(BASE+'sw.js').catch(()=>{}))}
const offBox=document.getElementById('off');
const offChk=()=>{if(offBox)offBox.style.display=navigator.onLine?'none':'block'};
addEventListener('online',offChk);addEventListener('offline',offChk);offChk();
if(!document.getElementById('go'))return;
const CF='https://speed.cloudflare.com';
const $=id=>document.getElementById(id);
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
const IATA={KHI:'Karachi, PK',LHE:'Lahore, PK',ISB:'Islamabad, PK',DXB:'Dubai, AE',AUH:'Abu Dhabi, AE',FJR:'Fujairah, AE',MCT:'Muscat, OM',DOH:'Doha, QA',BAH:'Bahrain',KWI:'Kuwait',RUH:'Riyadh, SA',JED:'Jeddah, SA',DMM:'Dammam, SA',BOM:'Mumbai, IN',DEL:'New Delhi, IN',MAA:'Chennai, IN',BLR:'Bangalore, IN',HYD:'Hyderabad, IN',CCU:'Kolkata, IN',SIN:'Singapore',HKG:'Hong Kong',FRA:'Frankfurt, DE',LHR:'London, GB',AMS:'Amsterdam, NL',CDG:'Paris, FR',MRS:'Marseille, FR',IST:'Istanbul, TR',MXP:'Milan, IT',KBL:'Kabul, AF',CMB:'Colombo, LK',DAC:'Dhaka, BD',KTM:'Kathmandu, NP',NRT:'Tokyo, JP',IAD:'Ashburn, US',LAX:'Los Angeles, US'};
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const set=(id,t)=>{$(id).textContent=t};
const setV=(id,v,u)=>{$(id).innerHTML=esc(v)+'<small>'+esc(u)+'</small>'};
const fmt=v=>v>=100?v.toFixed(0):v>=10?v.toFixed(1):v.toFixed(2);

/* ---------- gauge ---------- */
const CX=150,CY=140,R=110,A0=135,SW=270,MAX=1000;
const pt=a=>{const r=a*Math.PI/180;return[CX+R*Math.cos(r),CY+R*Math.sin(r)]};
const arcD=(a1,a2)=>{const[x1,y1]=pt(a1),[x2,y2]=pt(a2);return`M${x1} ${y1}A${R} ${R} 0 ${a2-a1>180?1:0} 1 ${x2} ${y2}`};
const scale=v=>Math.min(1,Math.log10(1+Math.max(0,v))/Math.log10(1+MAX));
$('trk').setAttribute('d',arcD(A0,A0+SW));
$('ticks').innerHTML=[0,1,5,10,50,100,500,1000].map(v=>{const a=(A0+SW*scale(v))*Math.PI/180;return`<text x="${CX+(R-26)*Math.cos(a)}" y="${CY+(R-26)*Math.sin(a)+3}">${v>=1000?'1G':v}</text>`}).join('');
let gShown=0,gTarget=0;
function gaugeTick(){gShown+=(gTarget-gShown)*0.2;const f=scale(gShown);$('arc').setAttribute('d',f<0.002?'':arcD(A0,A0+SW*f));set('gn',gShown<0.05?'0':fmt(gShown));requestAnimationFrame(gaugeTick)}
requestAnimationFrame(gaugeTick);
const gauge=(v,color)=>{gTarget=v;if(color)$('gstop').setAttribute('stop-color',color)};

/* ---------- sparkline ---------- */
let sDl=[],sUp=[];
function spark(){const c=$('spark'),d=devicePixelRatio||1,W=c.clientWidth,H=c.clientHeight;c.width=W*d;c.height=H*d;const x=c.getContext('2d');x.scale(d,d);x.clearRect(0,0,W,H);
 const mx=Math.max(1,...sDl,...sUp);[[sDl,'#22d3ee'],[sUp,'#a3e635']].forEach(([s,col])=>{if(s.length<2)return;x.beginPath();s.forEach((v,i)=>{const px=i/(Math.max(s.length,50)-1)*W,py=H-2-(v/mx)*(H-4);i?x.lineTo(px,py):x.moveTo(px,py)});x.strokeStyle=col;x.lineWidth=2;x.stroke()})}
const ro=new ResizeObserver(spark);ro.observe($('spark'));

/* ---------- network info ---------- */
const nc=navigator.connection;
function netLabel(){if(!nc){set('net','');return}const p=[];if(nc.type&&nc.type!=='unknown')p.push(nc.type);if(nc.effectiveType)p.push(nc.effectiveType.toUpperCase());if(nc.downlink)p.push('~'+nc.downlink+' Mbps est.');set('net',p.join(' · '))}
netLabel();
async function j(u,t=6000){const c=new AbortController();setTimeout(()=>c.abort(),t);const r=await fetch(u,{cache:'no-store',signal:c.signal});if(!r.ok)throw 0;return r}
/* Real owner of the network (ASN), e.g. AS9541 → Cyber Internet Services (Pvt) Ltd. */
const cleanHolder=h=>String(h||'').replace(/^[A-Z0-9][A-Z0-9-]*-(AP|AS|NET|PK)(\s+-)?\s+/,'').replace(/^AS\d+\s+/,'').replace(/,\s*[A-Z]{2}$/,'').trim();
const KNOWN_AS={17557:'PTCL',9541:'Cybernet / StormFiber (Cyber Internet Services)',56167:'Ufone (PTML)',45669:'Jazz (Jazzworld Pakistan)',24499:'Telenor Pakistan',59257:'Zong (CMPak Limited)',23674:'Nayatel',38193:'Transworld (TW1)'};
const ISP_ALIAS={'PTML':'Ufone (PTML)','CMPak Limited':'Zong (CMPak Limited)'};
async function asName(asn){
 if(KNOWN_AS[asn])return KNOWN_AS[asn];
 try{const r=await j('https://stat.ripe.net/data/as-overview/data.json?resource=AS'+asn);const d=await r.json();const h=cleanHolder(d?.data?.holder);if(h)return h}catch(e){}
 try{const r=await j('https://ipinfo.io/json');const d=await r.json();const o=String(d.org||'');if(o.startsWith('AS'+asn))return cleanHolder(o.replace(/^AS\d+\s+/,''))}catch(e){}
 return '';
}
let meta={};
async function loadInfo(){
 const [m,tr,v4,v6,who]=await Promise.allSettled([j(CF+'/meta').then(r=>r.json()),j(CF+'/cdn-cgi/trace').then(r=>r.text()),j('https://api.ipify.org?format=json').then(r=>r.json()),j('https://api64.ipify.org?format=json',4000).then(r=>r.json()),j('https://ipwho.is/').then(r=>r.json())]);
 const T={};if(tr.status==='fulfilled')tr.value.split('\n').forEach(l=>{const i=l.indexOf('=');if(i>0)T[l.slice(0,i)]=l.slice(i+1)});
 const M=m.status==='fulfilled'?m.value:{},W=who.status==='fulfilled'&&who.value.success!==false?who.value:{};
 const ip4=v4.status==='fulfilled'?v4.value.ip:(T.ip&&T.ip.includes('.')?T.ip:'');
 const ip6r=v6.status==='fulfilled'?v6.value.ip:'';const ip6=ip6r&&ip6r.includes(':')?ip6r:(T.ip&&T.ip.includes(':')?T.ip:'');
 set('iV4',ip4||'Not detected');set('iV6',ip6||'Not available');
 let isp=M.asOrganization||W.connection?.isp||W.connection?.org||'Unknown';isp=ISP_ALIAS[isp]||isp;
 // Ookla's ISP name, when the browser is allowed to read it
 j('https://www.speedtest.net/speedtest-config.php',5000).then(r=>r.text()).then(x=>{const m=/<client\b[^>]*\bisp="([^"]*)"/.exec(x);const o=m&&m[1].trim();if(o&&o!==isp){set('iIsp',o);set('iReg',isp);$('rReg').hidden=false;meta.isp=o;meta.reg=isp}}).catch(()=>{});set('iIsp',isp);
 const asn=M.asn||W.connection?.asn;set('iAsn',asn?'AS'+asn+' · looking up…':'Unknown');
 if(asn)asName(asn).then(n=>{set('iAsn',n?n+' · AS'+asn:'AS'+asn);meta.upstream=n||''});
 set('iLoc',[M.city||W.city,M.region||W.region,M.country||W.country_code].filter(Boolean).join(', ')||'Unknown');
 const colo=(typeof M.colo==='string'?M.colo:M.colo?.iata)||T.colo||'';
 set('iSrv',colo?(IATA[colo]||colo)+' ('+colo+')':'Unknown');
 set('iProto',[T.http,T.tls].filter(Boolean).join(' · ')||'HTTPS');
 meta={ip4,ip6,isp,asn,colo};
}
loadInfo();

/* ---------- ping ---------- */
async function pingOnce(){const t=performance.now();await fetch(CF+'/__down?bytes=0&r='+Math.random(),{cache:'no-store'});return performance.now()-t}
async function pingTest(n=20){const s=[];await pingOnce().catch(()=>{});for(let i=0;i<n;i++){try{const v=await pingOnce();s.push(v);gauge(0);set('ph','Ping '+v.toFixed(0)+' ms')}catch(e){}}
 if(!s.length)throw new Error('ping');const so=[...s].sort((a,b)=>a-b),med=so[Math.floor(so.length/2)];let jit=0;for(let i=1;i<s.length;i++)jit+=Math.abs(s[i]-s[i-1]);jit/=Math.max(1,s.length-1);return{ping:med,jitter:jit,min:so[0]}}

/* ---------- download ---------- */
let totalBytes=0;
async function downloadTest(sec=10,streams=6){
 const ctl=new AbortController();let bytes=0;const samples=[],loaded=[];let stop=false;
 const stream=async()=>{while(!stop){try{const r=await fetch(CF+'/__down?bytes=25000000&r='+Math.random(),{cache:'no-store',signal:ctl.signal});const rd=r.body.getReader();for(;;){const{done,value}=await rd.read();if(done)break;bytes+=value.length;totalBytes+=value.length}}catch(e){if(stop)return;await sleep(200)}}};
 const pinger=async()=>{await sleep(1500);while(!stop){try{loaded.push(await pingOnce())}catch(e){}await sleep(350)}};
 for(let i=0;i<streams;i++)stream();pinger();
 const t0=performance.now();let lastB=0,lastT=t0,warmB=0,warmT=0;sDl=[];
 while(performance.now()-t0<sec*1000){await sleep(250);const now=performance.now(),mbps=(bytes-lastB)*8/((now-lastT)/1000)/1e6;lastB=bytes;lastT=now;
  if(now-t0>1500){if(!warmT){warmT=now;warmB=bytes}samples.push(mbps)}sDl.push(mbps);spark();gauge(mbps);}
 const end=performance.now();stop=true;ctl.abort();
 const avg=warmT?(bytes-warmB)*8/((end-warmT)/1000)/1e6:bytes*8/((end-t0)/1000)/1e6;
 return{mbps:avg,samples,loaded}}

/* ---------- upload ---------- */
const CHUNK=(()=>{const a=new Uint8Array(4*1024*1024),p=new Uint8Array(65536);crypto.getRandomValues(p);for(let i=0;i<a.length;i+=65536)a.set(p,i);return new Blob([a])})();
async function uploadTest(sec=10,streams=4){
 let bytes=0,stop=false;const xs=new Set(),samples=[];
 const stream=()=>new Promise(res=>{const go=()=>{if(stop)return res();const x=new XMLHttpRequest();let last=0;xs.add(x);
  x.upload.onprogress=e=>{bytes+=e.loaded-last;totalBytes+=e.loaded-last;last=e.loaded};
  x.onloadend=()=>{xs.delete(x);if(!stop)setTimeout(go,0);else res()};
  x.open('POST',CF+'/__up');x.send(CHUNK)};go()});
 for(let i=0;i<streams;i++)stream();
 const t0=performance.now();let lastB=0,lastT=t0,warmB=0,warmT=0;sUp=[];
 while(performance.now()-t0<sec*1000){await sleep(250);const now=performance.now(),mbps=(bytes-lastB)*8/((now-lastT)/1000)/1e6;lastB=bytes;lastT=now;
  if(now-t0>1500){if(!warmT){warmT=now;warmB=bytes}samples.push(mbps)}sUp.push(mbps);spark();gauge(mbps);}
 const end=performance.now();stop=true;xs.forEach(x=>x.abort());
 const avg=warmT?(bytes-warmB)*8/((end-warmT)/1000)/1e6:bytes*8/((end-t0)/1000)/1e6;
 return{mbps:avg,samples}}

/* ---------- classify ---------- */
const cv=a=>{if(a.length<3)return 1;const m=a.reduce((x,y)=>x+y,0)/a.length;if(!m)return 1;return Math.sqrt(a.reduce((x,y)=>x+(y-m)**2,0)/a.length)/m};
function classify(r){let s=0;const why=[];const sym=r.dl?r.up/r.dl:0;
 if(sym>=0.8){s+=35;why.push(`Upload is ${(sym*100).toFixed(0)}% of download — symmetric, typical of dedicated lines.`)}
 else if(sym>=0.5){s+=18;why.push(`Upload is ${(sym*100).toFixed(0)}% of download — partly symmetric.`)}
 else why.push(`Upload is only ${(sym*100).toFixed(0)}% of download — asymmetric, typical of shared broadband/GPON.`);
 if(r.jitter<2){s+=20;why.push(`Jitter ${r.jitter.toFixed(1)} ms — very stable.`)}else if(r.jitter<6){s+=10;why.push(`Jitter ${r.jitter.toFixed(1)} ms — fairly stable.`)}else why.push(`Jitter ${r.jitter.toFixed(1)} ms — unstable, often a sign of a busy shared line.`);
 const bloat=r.loaded-r.ping;if(bloat<15){s+=20;why.push(`Ping rises only ${Math.max(0,bloat).toFixed(0)} ms under load — little congestion.`)}else if(bloat<50){s+=10;why.push(`Ping rises ${bloat.toFixed(0)} ms under load — some congestion.`)}else why.push(`Ping rises ${bloat.toFixed(0)} ms under load — heavy congestion/bufferbloat.`);
 const v=(cv(r.dlS)+cv(r.upS))/2;if(v<0.12){s+=25;why.push(`Speed stayed steady through the test (±${(v*100).toFixed(0)}%).`)}else if(v<0.25){s+=12;why.push(`Speed varied a little (±${(v*100).toFixed(0)}%).`)}else why.push(`Speed varied a lot (±${(v*100).toFixed(0)}%) — bandwidth is being shared.`);
 const label=s>=70?'Likely dedicated':s>=40?'Mixed / semi-dedicated':'Likely shared';
 return{score:s,label,why}}

/* ---------- history ---------- */
const HK='nexspeed_hist';
const getH=()=>{try{return JSON.parse(localStorage.getItem(HK)||'[]')}catch(e){return[]}};
const putH=h=>{try{localStorage.setItem(HK,JSON.stringify(h.slice(0,20)))}catch(e){}};
function renderH(){const h=getH();$('hb').innerHTML=h.length?h.map(r=>`<tr><td>${esc(r.t)}</td><td>${esc(fmt(r.dl))}</td><td>${esc(fmt(r.up))}</td><td>${esc(r.ping.toFixed(0))}</td><td>${esc(r.jit.toFixed(1))}</td><td>${esc(r.type)}</td></tr>`).join(''):'<tr><td colspan="6" style="text-align:left;color:#8696a7">No tests yet.</td></tr>'}
renderH();
$('clr').onclick=()=>{putH([]);renderH()};
let lastText='';
$('copy').onclick=async()=>{if(!lastText)return;try{await navigator.clipboard.writeText(lastText);$('copy').textContent='Copied'}catch(e){$('copy').textContent='Copy failed'}setTimeout(()=>$('copy').textContent='Copy result',1500)};

/* ---------- run ---------- */
$('go').onclick=async()=>{
 if(!navigator.onLine){offChk();return}
 const b=$('go');b.disabled=true;b.textContent='Testing…';totalBytes=0;sDl=[];sUp=[];spark();
 ['vDl','vUp'].forEach(i=>setV(i,'—','Mbps'));['vPing','vJit','vLoad'].forEach(i=>setV(i,'—','ms'));
 try{
  set('ph','Measuring ping…');gauge(0,'#fbbf24');
  const p=await pingTest();setV('vPing',p.ping.toFixed(0),'ms');setV('vJit',p.jitter.toFixed(1),'ms');
  set('ph','Download…');gauge(0,'#22d3ee');
  const d=await downloadTest();setV('vDl',fmt(d.mbps),'Mbps');
  const ls=[...d.loaded].sort((a,b)=>a-b),lp=ls.length?ls[Math.floor(ls.length/2)]:p.ping;setV('vLoad',lp.toFixed(0),'ms');
  gauge(0);await sleep(400);set('ph','Upload…');gauge(0,'#a3e635');
  const u=await uploadTest();setV('vUp',fmt(u.mbps),'Mbps');
  gauge(0);set('ph','Done');setV('vData',(totalBytes/1e6).toFixed(0),'MB');
  const c=classify({dl:d.mbps,up:u.mbps,ping:p.ping,jitter:p.jitter,loaded:lp,dlS:d.samples,upS:u.samples});
  set('vb',c.label);$('vb').style.color=c.score>=70?'#a3e635':c.score>=40?'#fbbf24':'#f87171';$('vm').style.width=c.score+'%';
  $('why').innerHTML=c.why.map(w=>'<li>'+esc(w)+'</li>').join('')+'<li>Score: '+c.score+'/100</li>';
  const t=new Date().toLocaleString([], {day:'2-digit',month:'short',hour:'2-digit',minute:'2-digit'});
  const h=getH();h.unshift({t,dl:d.mbps,up:u.mbps,ping:p.ping,jit:p.jitter,type:c.label.replace('Likely ','')});putH(h);renderH();
  lastText=`NexSpeed result (${t})\nDownload: ${fmt(d.mbps)} Mbps\nUpload: ${fmt(u.mbps)} Mbps\nPing: ${p.ping.toFixed(0)} ms (under load ${lp.toFixed(0)} ms)\nJitter: ${p.jitter.toFixed(1)} ms\nLink: ${c.label} (${c.score}/100)\nISP: ${meta.isp||'-'}${meta.reg?' (IP registered to '+meta.reg+')':''}\nNetwork: ${meta.upstream||'-'} (AS${meta.asn||'-'})\nIPv4: ${meta.ip4||'-'}\nIPv6: ${meta.ip6||'-'}\nServer: ${IATA[meta.colo]||meta.colo||'-'}`;
 }catch(e){set('ph','Test failed — check connection');gauge(0)}
 b.disabled=false;b.textContent='Test again';netLabel();
};
})();
