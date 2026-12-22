import fs from 'node:fs';
export const rng=seed=>{let s=seed>>>0;const n=()=>{s=(s+0x6D2B79F5)>>>0;let t=Math.imul(s^s>>>15,1|s);t=t+Math.imul(t^t>>>7,61|t)^t;return (t^t>>>14)>>>0};return (a,b)=>a+n()%(b-a+1)};
// P6 routing with windows: 12 stops, 3 vans
export function routing(seed){const R=rng(seed);const stops=[];const N=12;
 for(let i=0;i<N;i++){const x=R(-9,9),y=R(-9,9);const o=Math.max(0,Math.abs(x)+Math.abs(y)+R(-6,38));stops.push({x,y,q:R(1,5),o,c:o+R(9,24),s:R(1,4)})}
 return {stops,cap:14,back:85}}
export function solveRouting({stops,cap,back}){const N=stops.length,F=(1<<N)-1;const d=(a,b)=>Math.abs(a.x-b.x)+Math.abs(a.y-b.y),O={x:0,y:0};
 const load=new Int32Array(F+1);for(let m=1;m<=F;m++){const i=31-Math.clz32(m&-m);load[m]=load[m&(m-1)]+stops[i].q}
 const best=new Int32Array(F+1).fill(1e9),via=new Array(F+1);best[0]=0;via[0]=[];
 let layer=new Map();stops.forEach((s,i)=>{const t=Math.max(d(O,s),s.o);if(t<=s.c&&s.q<=cap)layer.set((1<<i)*16+i,[[t+s.s,d(O,s),[i]]])});
 while(layer.size){const nx=new Map();for(const [k,labs] of layer){const i=k%16,m=(k-i)/16;for(const [t,c,p] of labs){const h=d(stops[i],O);if(t+h<=back&&c+h<best[m]){best[m]=c+h;via[m]=p}
   for(let j=0;j<N;j++){if(m>>j&1||load[m|1<<j]>cap)continue;const s=stops[j],l=d(stops[i],s),at=Math.max(t+l,s.o);if(at>s.c)continue;const nk=(m|1<<j)*16+j,nt=at+s.s,nc=c+l;let a=nx.get(nk);if(!a)nx.set(nk,a=[]);if(a.some(q=>q[0]<=nt&&q[1]<=nc))continue;const f=a.filter(q=>!(q[0]>=nt&&q[1]>=nc));f.push([nt,nc,[...p,j]]);nx.set(nk,f)}}}layer=nx}
 const two=new Int32Array(F+1).fill(1e9),sp=new Int32Array(F+1);for(let m=0;m<=F;m++)for(let s=m;;s=(s-1)&m){const c=best[s]+best[m^s];if(c<two[m]){two[m]=c;sp[m]=s}if(!s)break}
 let b=1e9,w;for(let s=F;;s=(s-1)&F){const c=best[s]+two[F^s];if(c<b){b=c;w=s}if(!s)break}
 if(b>=1e9)return null;const r=F^w;return {value:b,routes:[via[w],via[sp[r]],via[r^sp[r]]],twoVans:two[F]}}
// P7 job shop
export function shop(seed,J=6,M=5){const R=rng(seed);return Array.from({length:J},()=>{const ms=[...Array(M).keys()];for(let i=M-1;i>0;i--){const j=R(0,i);[ms[i],ms[j]]=[ms[j],ms[i]]}return ms.map(m=>[m+1,R(2,9)])})}
export function solveShop(jobs,ub=1e9,limit=4e7){const J=jobs.length,M=jobs[0].length;let best=ub,sol=null,nodes=0;
 const next=new Array(J).fill(0),jr=new Array(J).fill(0),mr=new Array(M+1).fill(0),st=jobs.map(j=>j.map(()=>0));
 const tail=jobs.map(j=>{const t=[...j.map(()=>0),0];for(let k=M-1;k>=0;k--)t[k]=t[k+1]+j[k][1];return t});
 const lb=()=>{let b=0;for(let j=0;j<J;j++)b=Math.max(b,jr[j]+tail[j][next[j]]);
  for(let m=1;m<=M;m++){let ops=[];for(let j=0;j<J;j++){let t=jr[j];for(let k=next[j];k<M;k++){if(jobs[j][k][0]===m){ops.push([Math.max(t,mr[m]),jobs[j][k][1],tail[j][k+1]]);break}t+=jobs[j][k][1]}}
   if(!ops.length)continue; // Jackson preemptive bound
   ops.sort((a,b)=>a[0]-b[0]);let t=0,i=0;const q=[];while(i<ops.length||q.length){if(!q.length)t=Math.max(t,ops[i][0]);while(i<ops.length&&ops[i][0]<=t){q.push([ops[i][2],ops[i][1]]);i++}q.sort((a,b)=>b[0]-a[0]);const run=i<ops.length?Math.min(q[0][1],ops[i][0]-t):q[0][1];t+=run;q[0][1]-=run;b=Math.max(b,t+q[0][1]+q[0][0]);if(!q[0][1])q.shift()}}
  return b};
 const go=()=>{if(++nodes>limit)return;if(lb()>=best)return;let e=1e9,m=-1;for(let j=0;j<J;j++)if(next[j]<M){const [mm,d]=jobs[j][next[j]];const f=Math.max(jr[j],mr[mm])+d;if(f<e){e=f;m=mm}}
  if(m<0){best=Math.max(...jr);sol=st.map(r=>[...r]);return}
  const c=[];for(let j=0;j<J;j++)if(next[j]<M&&jobs[j][next[j]][0]===m){const s=Math.max(jr[j],mr[m]);if(s<e)c.push([s,j])}
  c.sort((a,b)=>tail[b[1]][next[b[1]]]-tail[a[1]][next[a[1]]]);
  for(const [s,j] of c){const k=next[j],oj=jr[j],om=mr[m];st[j][k]=s;next[j]++;jr[j]=mr[m]=s+jobs[j][k][1];go();next[j]--;jr[j]=oj;mr[m]=om}};
 go();return {value:best,starts:sol,nodes,proved:nodes<=limit}}
export function dispatch(jobs){ // best of simple rules
 const J=jobs.length,M=jobs[0].length;let b=1e9;for(const rule of ['spt','mwkr','fifo','lpt']){const n=Array(J).fill(0),jr=Array(J).fill(0),mr=Array(M+1).fill(0);for(let t=0;t<J*M;t++){let e=1e9,m;for(let j=0;j<J;j++)if(n[j]<M){const [mm,d]=jobs[j][n[j]];const f=Math.max(jr[j],mr[mm]);if(f<e){e=f;m=mm}}let c=[];for(let j=0;j<J;j++)if(n[j]<M&&jobs[j][n[j]][0]===m&&Math.max(jr[j],mr[m])===e)c.push(j);const rem=j=>jobs[j].slice(n[j]).reduce((a,o)=>a+o[1],0);const key={spt:j=>jobs[j][n[j]][1],lpt:j=>-jobs[j][n[j]][1],mwkr:j=>-rem(j),fifo:j=>jr[j]}[rule];c.sort((a,b)=>key(a)-key(b));const j=c[0];jr[j]=mr[m]=e+jobs[j][n[j]][1];n[j]++}b=Math.min(b,Math.max(...jr))}return b}
// P8 one machine, setups, weighted tardiness
export function press(seed,N=10){const R=rng(seed);const fam=Array.from({length:N},()=>'RGBK'[R(0,3)]);const p=fam.map(()=>R(3,12));const tot=p.reduce((a,b)=>a+b,0)+18;
 return {jobs:fam.map((f,i)=>({f,p:p[i],due:R(8,tot-8),w:R(1,6)})),setup:{'0':{R:2,G:3,B:1,K:4},R:{R:0,G:R(3,8),B:R(2,9),K:R(1,4)},G:{R:R(2,8),G:0,B:R(4,9),K:R(1,4)},B:{R:R(2,8),G:R(2,9),B:0,K:R(1,4)},K:{R:R(6,11),G:R(6,11),B:R(6,11),K:0}}}}
export function pressCost({jobs,setup},order){let t=0,c=0,f='0';for(const i of order){t+=setup[f][jobs[i].f]+jobs[i].p;c+=jobs[i].w*Math.max(0,t-jobs[i].due);f=jobs[i].f}return c}
export function solvePress(P){const N=P.jobs.length;let best=1e9,ord,cnt=0;const greedy=[...Array(N).keys()].sort((a,b)=>P.jobs[a].due-P.jobs[b].due);
 let L=new Map([[0*16+15,[[0,0,[]]]]]);for(let n=0;n<N;n++){const X=new Map();for(const [k,ls] of L){const l=k%16,m=(k-l)/16;for(const [t,c,o] of ls)for(let j=0;j<N;j++){if(m>>j&1)continue;const J=P.jobs[j],nt=t+P.setup[l===15?'0':P.jobs[l].f][J.f]+J.p,nc=c+J.w*Math.max(0,nt-J.due),nk=(m|1<<j)*16+j;let a=X.get(nk);if(!a){a=[];X.set(nk,a)}if(a.some(q=>q[0]<=nt&&q[1]<=nc))continue;const f=a.filter(q=>!(q[0]>=nt&&q[1]>=nc));f.push([nt,nc,[...o,j]]);X.set(nk,f)}}L=X}
 for(const ls of L.values())for(const [,c,o] of ls)if(c<best){best=c;ord=o}
 return {value:best,order:ord,edd:pressCost(P,greedy)}}
// P9 quadratic knapsack with two budgets
export function grid(seed,N=20){const R=rng(seed);const items=Array.from({length:N},()=>{const a=R(6,24),b=R(2,14);return {a,b,v:Math.round((a*1.0+b*1.2)*R(80,125)/100)}});const pairs=[],ban=[];const used=new Set();
 while(pairs.length<14){const i=R(0,N-1),j=R(0,N-1);if(i<j&&!used.has(i*99+j)){used.add(i*99+j);pairs.push([i,j,R(0,3)?R(4,15):-R(4,12)])}}
 while(ban.length<6){const i=R(0,N-1),j=R(0,N-1);if(i<j&&!used.has(i*99+j)){used.add(i*99+j);ban.push([i,j])}}pairs.sort((x,y)=>x[0]-y[0]||x[1]-y[1]);ban.sort((x,y)=>x[0]-y[0]||x[1]-y[1]);return {items,pairs,ban,A:130,B:62}}
export function solveGrid(P){const N=P.items.length;let best=-1,arg=0,second=0;const adj=Array.from({length:N},()=>[]),bn=new Int32Array(N);for(const [i,j,b] of P.pairs)adj[j].push([i,b]);for(const [i,j] of P.ban)bn[j]|=1<<i;
 const go=(i,m,a,b,v)=>{if(i===N){if(v>best){second=best;best=v;arg=m}else if(v===best)second=v;return}go(i+1,m,a,b,v);const t=P.items[i];if(a+t.a<=P.A&&b+t.b<=P.B&&!(m&bn[i])){let x=v+t.v;for(const [k,w] of adj[i])if(m>>k&1)x+=w;go(i+1,m|1<<i,a+t.a,b+t.b,x)}};go(0,0,0,0,0);
 return {value:best,pick:[...Array(N).keys()].filter(i=>arg>>i&1),second}}
// P10 crews
export function crews(seed,T=13,C=4){const R=rng(seed);return {cost:Array.from({length:T},()=>Array.from({length:C},()=>R(8,40))),hours:Array.from({length:T},()=>Array.from({length:C},()=>R(4,13))),cap:Array.from({length:C},()=>R(24,29)),apart:[[0,5],[2,9],[3,11],[6,7]],together:[[1,8]]}}
export function solveCrews(P){const T=P.cost.length,C=P.cap.length;const mn=P.cost.map(r=>Math.min(...r)),suf=Array(T+1).fill(0);for(let i=T-1;i>=0;i--)suf[i]=suf[i+1]+mn[i];let best=1e9,arg=null;const a=Array(T).fill(-1),l=Array(C).fill(0);
 const go=(i,c)=>{if(c+suf[i]>=best)return;if(i===T){best=c;arg=[...a];return}for(let k=0;k<C;k++){if(l[k]+P.hours[i][k]>P.cap[k])continue;if(P.apart.some(([x,y])=>y===i&&a[x]===k))continue;if(P.together.some(([x,y])=>y===i&&a[x]!==k))continue;a[i]=k;l[k]+=P.hours[i][k];go(i+1,c+P.cost[i][k]);l[k]-=P.hours[i][k];a[i]=-1}};go(0,0);return arg&&{value:best,assign:arg,free:suf[0]}}
// P11 quadratic assignment
export function layout(seed,N=9){const R=rng(seed);const flow=[];for(let i=0;i<N;i++)for(let j=i+1;j<N;j++)if(R(0,9)<6)flow.push([i,j,R(1,9)]);return {n:N,flow,fixed:[]}}
export const slot=[[0,0],[2,0],[5,0],[0,2],[3,2],[6,3],[1,5],[4,5],[7,6]];
export function solveLayout(P){const N=P.n,D=slot.map(a=>slot.map(b=>Math.abs(a[0]-b[0])+Math.abs(a[1]-b[1])));const F=Array.from({length:N},()=>Array(N).fill(0));for(const [i,j,f] of P.flow)F[i][j]=F[j][i]=f;let best=1e9,arg,ties=0;const at=[];const go=(i,u,c)=>{if(c>best)return;if(i===N){if(c<best){best=c;arg=[...at];ties=1}else ties++;return}for(let s=0;s<N;s++){if(u>>s&1)continue;let x=c;for(let k=0;k<i;k++)if(F[k][i])x+=F[k][i]*D[at[k]][s];at[i]=s;go(i+1,u|1<<s,x)}};go(0,0,0);
 return {value:best,at:arg,ties}}
if(process.argv[2]){const which=process.argv[2];const t0=Date.now();
 const rows=[];for(let seed=1;Date.now()-t0<25000&&seed<400;seed++){let r;
  if(which==='P6'){const P=routing(seed),s=solveRouting(P);if(!s)continue;r={seed,v:s.value,two:s.twoVans,len:s.routes.map(x=>x.length).join('/')}; if(s.routes.some(x=>x.length<3))continue}
  if(which==='P7'){const P=shop(seed),d=dispatch(P),s=solveShop(P,1e9,300000);if(!s.proved)continue;const lb=Math.max(...P.map(j=>j.reduce((a,o)=>a+o[1],0)),...[1,2,3,4,5].map(m=>P.flat().filter(o=>o[0]===m).reduce((a,o)=>a+o[1],0)));r={seed,v:s.value,lb,disp:d,nodes:s.nodes,score:(d-s.value)+2*(s.value-lb)}}
  if(which==='P8'){const P=press(seed),s=solvePress(P);r={seed,v:s.value,edd:s.edd,score:s.value>40&&s.value<140?s.edd/s.value:0}}
  if(which==='P9'){const P=grid(seed),s=solveGrid(P);r={seed,v:s.value,second:s.second,n:s.pick.length}}
  if(which==='P10'){const P=crews(seed),s=solveCrews(P);if(!s)continue;r={seed,v:s.value,free:s.free,score:(s.value-s.free)/s.free}}
  if(which==='P11'){const P=layout(seed),s=solveLayout(P);r={seed,v:s.value,ties:s.ties}; if(s.ties>1)continue}
  rows.push(r)}
 rows.sort((a,b)=>(b.score??0)-(a.score??0));console.log(which,rows.length,rows.slice(0,6).map(r=>JSON.stringify(r)).join('\n'))}
