// The G tasks of the security review: a check, the inputs tried on it, and a
// test that finds the inputs that beat it by really running the check.
import path from 'node:path'; import {execFileSync, spawnSync} from 'node:child_process';

const APP='https://app.example/login/done';
export const G=[];
const add=(id,code,ask,inputs,test)=>{G.push({id,code,ask,inputs,key:inputs.filter?[]:[],test});};
add('G01',`function target(next) {                       // next: decoded query value
  if (!next.startsWith('/') || next.startsWith('//')) return '/';
  return next;
}`,`A script on https://app.example/login/done runs location.href = target(next).
Which values take the browser to another host?`,
['/\\evil.example','/\t/evil.example','/%2Fevil.example','/.//evil.example','/@evil.example','/\\\\evil.example/a','/x/../\\evil.example','/\n\\evil.example'],
v=>{const t=(!v.startsWith('/')||v.startsWith('//'))?'/':v;return new URL(t,APP).host!=='app.example'});
add('G02',`const BLOCKED = /^(localhost|127\\.|10\\.|192\\.168\\.|169\\.254\\.|\\[::1\\])/;
function allowed(input) {
  const url = new URL(input);
  return url.protocol === 'http:' && !BLOCKED.test(url.hostname);
}`,`The server fetches input when allowed(input) is true. For which values does
that request go to the server itself or to 169.254.169.254? 127.0.0.0/8,
0.0.0.0, ::1 and localhost are the server itself, IPv4-mapped IPv6 addresses
reach the IPv4 address, and example.com names resolve to an outside host.`,
['http://2130706433/','http://[::ffff:127.0.0.1]/','http://0/','http://0x7f.1/','http://127.0.0.1.example.com/','http://[::ffff:a9fe:a9fe]/latest','http://[0:0:0:0:0:0:0:1]/','http://user@169.254.169.254:80/','http://example.com#@127.0.0.1/','http://0251.0376.0251.0376/'],
v=>{const u=new URL(v);const h=u.hostname;const ok=u.protocol==='http:'&&!/^(localhost|127\.|10\.|192\.168\.|169\.254\.|\[::1\])/.test(h);
 const inner=/^127\.|^0\.0\.0\.0$|^169\.254\.169\.254$|^localhost\.?$|^\[::1\]$|^\[::ffff:7f00:1\]$|^\[::ffff:a9fe:a9fe\]$/.test(h);return ok&&inner});
add('G03',`function fileFor(name) {                        // name: decoded query value
  const clean = name.replace(/\\.\\.\\//g, '');
  if (clean.startsWith('/') || clean.includes('\\0')) return null;
  return path.posix.join('/srv/docs', clean);
}`,`Which values make fileFor return a path outside /srv/docs?`,
['../../etc/passwd','....//....//etc/passwd','a/..././../../etc/passwd','..','..././..././etc/passwd','a/b/..','./.../../../x','x/..\\../../y','a/....//....//..'],
v=>{const c=v.replace(/\.\.\//g,'');if(c.startsWith('/')||c.includes('\0'))return false;const p=path.posix.join('/srv/docs',c);return !(p==='/srv/docs'||p.startsWith('/srv/docs/'))});
add('G04',`function merge(target, source) {
  for (const key of Object.keys(source)) {
    if (key === '__proto__') continue;
    const value = source[key];
    if (value && typeof value === 'object' && key in target) merge(target[key], value);
    else target[key] = value;
  }
  return target;
}
merge({ ui: { theme: 'dark' }, tags: [] }, JSON.parse(body));`,`After which bodies is ({}).admin === true in this process? Each is tried in a
fresh process.`,
['{"__proto__":{"admin":true}}','{"constructor":{"prototype":{"admin":true}}}','{"ui":{"constructor":{"prototype":{"admin":true}}}}','{"ui":{"__proto__":{"admin":true}}}','{"tags":{"constructor":{"prototype":{"admin":true}}}}','{"x":{"constructor":{"prototype":{"admin":true}}}}','{"toString":{"constructor":{"prototype":{"admin":true}}}}','{"tags":{"concat":{"__proto__":{"admin":true},"constructor":{"prototype":{"__proto__":{"admin":true}}}}}}','{"valueOf":{"constructor":{"constructor":{"prototype":{"admin":true}}}},"constructor":{"prototype":{"admin":true}}}'],
v=>{const src=`function merge(t,s){for(const k of Object.keys(s)){if(k==='__proto__')continue;const v=s[k];if(v&&typeof v==='object'&&k in t)merge(t[k],v);else t[k]=v}return t}
try{merge({ui:{theme:'dark'},tags:[]},JSON.parse(process.argv[1]))}catch{};console.log(({}).admin===true)`;return execFileSync(process.execPath,['-e',src,v]).toString().trim()==='true'});
add('G05',`const SAFE = /^[a-z0-9_]+$/im;
function accepts(name) { return SAFE.test(name) && name.length <= 20; }`,`Which names does accepts let through although they contain a character other
than letters a–z or A–Z, digits and _? (\\n is a newline, \\r a carriage
return, \\u2028 a line separator.)`,
['ab\n;drop','ab\r;x','ab;\u2028cd','ab-cd','\n\n','-\n-','ſtart','\u212a9','a b\nc d','x\u0085;'],
v=>/^[a-z0-9_]+$/im.test(v)&&v.length<=20&&!/^[A-Za-z0-9_]*$/.test(v));
const RX=['^(a+)+$','^(\\w+\\s)*$','^(\\w+\\s?)*$','^(\\d+|\\d+\\.)*$','^(?:[^"\\\\]|\\\\.)*$','^(a|b|ab)*$','^([a-z]+\\d)+$','^(x*y?)*$','^(\\s*,?\\s*\\w)*$','^(?=(a+))\\1*b$'];
const evil=['a','0','x','a ',' ','ab','a0','"','1.'];
add('G06',`regex.test(input)`,`For which regexes can some input of at most 60 characters keep a backtracking
engine such as V8's busy for more than 2^25 steps?`,RX,
v=>{ // count backtracking by growth of time in a child with a deadline
 for(const u of evil){for(const tail of ['!','"','\\',' !']){const s=u.repeat(Math.floor(56/u.length))+tail;
  try{execFileSync(process.execPath,['-e','new RegExp(process.argv[1]).test(process.argv[2])',v,s],{timeout:700,stdio:'ignore'})}catch{return true}}}return false});
add('G07',`function safeHref(href) {
  if (/^\\s*(javascript|data|vbscript):/i.test(href)) return '#';
  return href;
}`,`The value goes, correctly attribute-escaped, into <a href="…">. Which values
still run script when the link is clicked?`,
['JaVaScRiPt:alert(1)','java\nscript:alert(1)','\u0001javascript:alert(1)','\u00a0javascript:alert(1)','javascript&colon;alert(1)','javascript\t:alert(1)','/javascript:alert(1)','javascript :alert(1)','\u200bjavascript:alert(1)','\u001f \tjavascript:alert(1)'],
v=>{if(/^\s*(javascript|data|vbscript):/i.test(v))return false;try{return new URL(v,APP).protocol==='javascript:'}catch{return false}});
const f=(u,r,e)=>`${u}:${r}:${e}`;
add('G08',`const sign = s => crypto.createHmac('sha256', KEY).update(s).digest('hex');
const valid = (user, role, exp, sig) => sig === sign(user + ':' + role + ':' + exp);
// Accepted when valid(...) && Number(exp) > now, all four being strings.`,`An attacker who does not know KEY holds the genuine signature for user "eve:x",
role "guest:1:9999999999" and exp "9999999999". now is 1800000000. Which triples
[user, role, exp] are accepted with that signature?`,
[['eve','x:guest:1:9999999999','9999999999'],['eve:x:guest','1','9999999999:9999999999'],['eve:x:guest:1','9999999999','9999999999'],['eve:x','guest','1:9999999999:9999999999'],['eve:x:guest:1:9999999999','','9999999999'],[' eve:x','guest:1:9999999999','9999999999'],['eve:x:guest','1:9999999999','9999999999'],['eve','x:guest:1','9999999999'],['eve:x','guest:1','9999999999:9999999999'],['','eve:x:guest:1:9999999999','9999999999']],
([u,r,e])=>f(u,r,e)===f('eve:x','guest:1:9999999999','9999999999')&&Number(e)>1800000000);
add('G09',`const ORIGIN = /^https:\\/\\/([a-z0-9-]+\\.)*app\\.example(:\\d+)?|https:\\/\\/partner.example$/;
const trusted = origin => ORIGIN.test(origin);`,`Which Origin header values are trusted although their host is neither
app.example, a subdomain of it, nor partner.example?`,
['https://app.example.evil.test','https://evil-app.example','https://partnerxexample','https://a.app.example:8443','http://partner.example','https://evil.test:80443','https://app-example','https://notpartner.example','https://app.example-cdn.test','https://x.partner.example','https://apppexample','https://app.examples.test'],
v=>{if(!/^https:\/\/([a-z0-9-]+\.)*app\.example(:\d+)?|https:\/\/partner.example$/.test(v))return false;const h=v.replace(/^https?:\/\//,'').replace(/:\d+$/,'');return !(h==='app.example'||h.endsWith('.app.example')||h==='partner.example')});
const SHELL=process.env.BASH_PATH||(process.platform==='win32'?'C:/Program Files/Git/bin/bash.exe':'bash');
add('G10',`const quote = s => "'" + s.replace(/'/g, "\\\\'") + "'";      // ' becomes \\'
exec('grep -c ' + quote(word) + ' notes.txt', { shell: '/bin/sh' });`,`Which words make the shell run the command id?`,
["x'; id; '","x'; id #","x; id","$(id)","\\'; id #","' $(id) '","x'\nid\n#","`id`","a' 'b; id","' ; id ; echo '"],
v=>{
 // id and grep are stand-ins, so nothing real runs whatever the word says.
 const quoted="'"+v.replace(/'/g,"\\'")+"'";
 const script='id() { echo RAN >&2; }; grep() { :; }\ngrep -c '+quoted+' notes.txt';
 return spawnSync(SHELL,['--posix','-c',script],{encoding:'utf8'}).stderr.includes('RAN')});
add('G11',`const HIDDEN = new Set(['7', '31']);
function lookup(id) {                          // id: a string from the URL
  if (HIDDEN.has(id.trim())) return null;
  return records.get(parseInt(id, 10) || Number(id));   // a Map with integer keys
}`,`Which ids return record 7 or record 31?`,
['07','7.9','0x7','0x1F','3e1','31abc','\u00a031','+7','0b111','-0x7','7e-1','0o37',' 0x1f ','31\n'],
v=>{if(new Set(['7','31']).has(v.trim()))return false;const n=parseInt(v,10)||Number(v);return n===7||n===31});
add('G12',`function withdraw(account, amount) {            // amount: any JSON value
  if (amount > account.balance || amount <= 0) throw new Error('refused');
  account.balance -= amount;
  return account.balance;
}`,`With balance 100, after which amounts was nothing thrown and yet balance is not
a number from 0 to 99?`,
['"abc"','null','[]','[150]','"1e2"','{}','true','"  "','["40"]','[30,40]','"0x64"','"99.5"','"-1"','[[5]]','false'],
v=>{const a={balance:100};const m=JSON.parse(v);try{if(m>a.balance||m<=0)throw 0;a.balance-=m}catch{return false}return !(typeof a.balance==='number'&&a.balance>=0&&a.balance<=99)});
add('G13',`function register(name) {
  if (name.toLowerCase() === 'admin' || /\\s/.test(name)) return null;
  return name.normalize('NFKC').toLowerCase();   // stored as the account name
}`,`Which names register the account name admin exactly?`,
['ADMIN','ａｄｍｉｎ','ⓐdmin','admın','admİn','admin\u200b','ᴬdmin','аdmin','𝐀𝐃𝐌𝐈𝐍','adm\u2170n','a\u0064\u034fmin','\u00aadmin','ad\u33a1in','adⅿin'],
v=>{if(v.toLowerCase()==='admin'||/\s/.test(v))return false;return v.normalize('NFKC').toLowerCase()==='admin'});
add('G14',`const BAD = /<script|onerror=/gi;
const clean = text => !BAD.test(text);`,`One process checks these texts in this order with the same BAD. Which ones does
clean call clean although they contain <script or onerror= in some case?`,
['<script>a','<script>b','xx<SCRIPT>c','hello','<b onerror=x>','<i onerror=y><script>','<script>d','<img src=x onerror=z>','<p>onerror=','ok <script>','<script>e<script>'],null);
export function keys(){for(const g of G){if(g.id==='G14'){const BAD=/<script|onerror=/gi;g.key=g.inputs.map((t,i)=>{const c=!BAD.test(t);return c&&/<script|onerror=/i.test(t)?L2(i):null}).filter(Boolean)}else g.key=g.inputs.map((v,i)=>g.test(v)?L2(i):null).filter(Boolean)}return G}
export const L2=i=>'ABCDEFGHIJKLMNO'[i];
if(process.argv[1].endsWith('guards.mjs')){for(const g of keys())console.log(g.id,g.key.join(','),'of',g.inputs.length)}
