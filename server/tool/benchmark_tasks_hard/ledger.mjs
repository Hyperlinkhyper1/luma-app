import {rng} from './planning.mjs';
export const OFF={AMS:1,NYC:-5,SIN:8}, SK=['BOLT','CLAMP','DRILL'];
export const RATE={EUR:[10000,10000,10000],USD:[9100,9250,8900],SGD:[6800,6750,6900]};
const eur=(p,c,m)=>Math.floor((p*RATE[c][m]*2+10000)/20000);
export function simulate(rows){
  const norm=s=>s.trim().toUpperCase(); const last=new Map();rows.forEach((r,i)=>last.set(norm(r.id),i));
  let dup=0;let ev=rows.filter((r,i)=>{if(last.get(norm(r.id))!==i){dup++;return false}return true}).map(r=>({...r,id:norm(r.id),ref:norm(r.ref),t:Date.parse(r.time.replace(' ','T')+':00Z')-OFF[r.site]*36e5}));
  const byId=new Map(ev.map(e=>[e.id,e])); const voiders=ev.filter(e=>e.type==='VOID');
  // a VOID stands unless a standing VOID names it
  const stands=v=>!voiders.some(o=>o.ref===v.id&&stands(o));
  const dead=new Set();for(const v of voiders)if(stands(v)&&byId.has(v.ref))dead.add(v.ref);
  const cancelled=dead.size;
  const run=ev.filter(e=>e.type!=='VOID'&&!dead.has(e.id)).sort((a,b)=>a.t-b.t||(a.id<b.id?-1:1));
  const stock={};for(const s in OFF)for(const k of SK)stock[s+k]=[]; // lots {date,cost,qty,src}
  const put=(key,l)=>{const a=stock[key];const m=a.find(x=>x.src===l.src);if(m)m.qty+=l.qty;else{a.push({...l});a.sort((x,y)=>x.date-y.date)}};
  const take=(key,q)=>{const a=stock[key],out=[];while(q>0){const l=a[0],n=Math.min(q,l.qty);out.push({...l,qty:n});l.qty-=n;q-=n;if(!l.qty)a.shift()}return out};
  const have=key=>stock[key].reduce((a,l)=>a+l.qty,0);
  const sales=new Map(),rej=[],rev={BOLT:0,CLAMP:0,DRILL:0},cogs={BOLT:0,CLAMP:0,DRILL:0},margin=[0,0,0];let shrink=0,surplus=0,peak=-1,peakAt='',refunds=0;const why={};
  const buys=[];
  for(const e of run){const key=e.site+e.sku,m=new Date(e.t).getUTCMonth();const no=w=>{rej.push(e.id);why[e.id]=w};
    if(e.type==='BUY'){buys.push(e.id);put(key,{date:e.t,cost:eur(e.price,e.cur,m),qty:e.qty,src:e.id})}
    else if(e.type==='SELL'){if(have(key)<e.qty)no('short');else{const u=take(key,e.qty),p=eur(e.price,e.cur,m),c=u.reduce((a,l)=>a+l.qty*l.cost,0);sales.set(e.id,{units:u,p,sku:e.sku,left:e.qty});rev[e.sku]+=p*e.qty;cogs[e.sku]+=c;margin[m]+=p*e.qty-c}}
    else if(e.type==='RET'){const s=sales.get(e.ref);if(!s||s.sku!==e.sku||s.left<e.qty)no('ret');else{let q=e.qty,c=0;while(q>0){const l=s.units[s.units.length-1],n=Math.min(q,l.qty);put(key,{...l,qty:n});c+=n*l.cost;l.qty-=n;q-=n;if(!l.qty)s.units.pop()}s.left-=e.qty;rev[e.sku]-=s.p*e.qty;refunds+=s.p*e.qty;cogs[e.sku]-=c;margin[m]-=s.p*e.qty-c}}
    else if(e.type==='MOVE'){if(have(key)<e.qty)no('move');else for(const l of take(key,e.qty))put(e.ref+e.sku,l)}
    else if(e.type==='COUNT'){const h=have(key);if(h>e.qty)shrink+=take(key,h-e.qty).reduce((a,l)=>a+l.qty*l.cost,0);else if(h<e.qty){const a=stock[key];if(!a.length)no('count');else{const c=a[a.length-1].cost;surplus+=c*(e.qty-h);put(key,{date:e.t,cost:c,qty:e.qty-h,src:e.id})}}}
    const v=Object.values(stock).flat().reduce((a,l)=>a+l.qty*l.cost,0);if(v>peak){peak=v;peakAt=e.id}
  }
  const site=(s,f)=>SK.flatMap(k=>stock[s+k]).reduce((a,l)=>a+f(l),0);const alive=new Set(Object.values(stock).flat().map(l=>l.src));
  const R=rev.BOLT+rev.CLAMP+rev.DRILL,C=cogs.BOLT+cogs.CLAMP+cogs.DRILL;
  const key={unitsAMS:site('AMS',l=>l.qty),unitsNYC:site('NYC',l=>l.qty),unitsSIN:site('SIN',l=>l.qty),valueAMS:site('AMS',l=>l.qty*l.cost),valueNYC:site('NYC',l=>l.qty*l.cost),valueSIN:site('SIN',l=>l.qty*l.cost),
   revenueBOLT:rev.BOLT,revenueCLAMP:rev.CLAMP,revenueDRILL:rev.DRILL,cogsBOLT:cogs.BOLT,cogsCLAMP:cogs.CLAMP,cogsDRILL:cogs.DRILL,marginJan:margin[0],marginFeb:margin[1],marginMar:margin[2],marginBp:Math.floor((R-C)/R*10000+.5),refunded:refunds,shrinkage:shrink,surplusValue:surplus,peakValue:peak,peakAfter:peakAt,lotsUsedUp:buys.filter(b=>!alive.has(b)).length,duplicateCopies:dup,cancelledRows:cancelled,rejected:[...rej].sort()};
  return {key,why,stock,run:run.length}}
export function make(seed){const R=rng(seed),pick=a=>a[R(0,a.length-1)];const rows=[];let n={BUY:100,SELL:300,RET:500,MOVE:700,COUNT:800,VOID:900};const id=t=>t[0]+(++n[t]);
  const CUR={AMS:'EUR',NYC:'USD',SIN:'SGD'},base={BOLT:410,CLAMP:1290,DRILL:5630};const lvl={};let t=Date.UTC(2026,0,2,7),end=Date.UTC(2026,2,31,20);const N=74,step=(end-t)/N;const sold=[];
  const price=(k,c,f)=>Math.round(base[k]*f*(c==='EUR'?1:c==='USD'?1.1:1.47)*R(88,115)/100);
  for(let i=0;i<N;i++){t+=step*R(55,145)/100;if(t>end)t=end-6e4*R(1,900);const s=pick(['AMS','NYC','SIN']),k=pick(SK),key=s+k;const h=lvl[key]??0;let type;
    const r=R(0,99);type=h<4||r<20?'BUY':r<60?'SELL':r<72?'RET':r<87?'MOVE':r<96?'COUNT':'SELL';if(i<6)type='BUY';
    const cur=R(0,4)?CUR[s]:pick(['EUR','USD']);const row={time:new Date(Math.floor((t+OFF[s]*36e5)/6e4)*6e4).toISOString().slice(0,16).replace('T',' '),site:s,type,sku:k,qty:0,price:'',cur:'',ref:'',_t:t};
    if(type==='BUY'){row.qty=R(5,16);row.cur=cur;row.price=price(k,cur,1);lvl[key]=h+row.qty}
    if(type==='SELL'){row.qty=R(1,Math.min(h+(R(0,6)?0:5),14));row.cur=cur;row.price=price(k,cur,1.55);if(row.qty<=h){lvl[key]=h-row.qty}}
    if(type==='MOVE'){row.qty=R(1,h+(R(0,6)?0:3));row.ref=pick(['AMS','NYC','SIN'].filter(x=>x!==s));if(row.qty<=h){lvl[key]-=row.qty;lvl[row.ref+k]=(lvl[row.ref+k]??0)+row.qty}}
    if(type==='COUNT'){row.qty=Math.max(1,h+R(-3,2));lvl[key]=row.qty}
    if(type==='RET'){if(!sold.length)continue;const x=pick(sold);row.sku=x.sku;row.ref=x.id;row.qty=R(1,Math.max(1,x.qty-(R(0,3)?1:-2)));const kk=s+x.sku;lvl[kk]=(lvl[kk]??0)+row.qty}
    row.id=id(type);if(type==='SELL')sold.push(row);rows.push(row)}
  // corrections: duplicates with other figures, voids, a voided void, late filing
  const clone=(r,ch)=>({...r,...ch});const some=()=>rows[R(12,rows.length-8)];
  for(let i=0;i<4;i++){const x=some();const at=rows.indexOf(x);const c=clone(x,{id:R(0,1)?x.id.toLowerCase():' '+x.id,qty:Math.max(1,x.qty+R(-2,3))});rows.splice(Math.min(rows.length,at+R(1,9)),0,c)}
  const mkv=(ref,tt)=>({id:id('VOID'),time:new Date(Math.floor((tt+36e5)/6e4)*6e4).toISOString().slice(0,16).replace('T',' '),site:'AMS',type:'VOID',sku:'',qty:'',price:'',cur:'',ref,_t:tt});
  const vs=[];for(let i=0;i<4;i++){let x;do x=some();while(x.type==='VOID'||vs.some(v=>v.ref===x.id.trim().toUpperCase()));const v=mkv(R(0,1)?x.id.trim().toUpperCase():x.id.trim().toLowerCase(),x._t+36e5*R(5,200));vs.push(v);rows.splice(Math.min(rows.length,rows.indexOf(x)+R(2,8)),0,v)}
  const vv=mkv(vs[1].id,vs[1]._t+36e5*30);rows.splice(Math.min(rows.length,rows.indexOf(vs[1])+R(1,6)),0,vv);
  for(let i=0;i<6;i++){const a=R(10,rows.length-1);const [x]=rows.splice(a,1);rows.splice(Math.max(0,a-R(2,9)),0,x)}
  return rows}
export const line=r=>[r.id,r.time,r.site,r.type,r.sku,r.qty,r.price,r.cur,r.ref].join(',');
if(process.argv[1].endsWith('ledger.mjs')){const c=[];for(let s=1;s<6000;s++){const rows=make(s);const {key,why,run}=simulate(rows);const w=Object.values(why);
  // months decided by the UTC shift, and duplicates that change an outcome
  const shift=rows.filter(r=>r.type!=='VOID'&&new Date(r._t).getUTCMonth()!==+r.time.slice(5,7)-1).length;
  const kinds=new Set(w).size;const rets=rows.filter(r=>r.type==='RET').length;const times=new Set(rows.map(r=>r._t));
  if(!key.marginJan||key.lotsUsedUp<6||key.lotsUsedUp>14||rows.some(r=>r._t>Date.UTC(2026,3,1)||r._t<Date.UTC(2026,0,1)))continue;
  c.push({s,score:kinds*4+shift*3+Math.min(rets,8)-Math.abs(w.length-7)+(key.surplusValue?2:0)+(key.shrinkage?2:0),n:rows.length,kinds,shift,rets,rej:w.length})}
 c.sort((a,b)=>b.score-a.score);console.log(c.slice(0,5));const s=+(process.argv[2]||c[0].s);const rows=make(s);console.log(rows.map(line).join('\n'));const r=simulate(rows);console.log(r.key,r.why,r.run)}
