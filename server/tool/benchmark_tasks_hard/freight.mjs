const D=86400000,H=3600000,M=60000;
const OFF={Rotterdam:1,Lisbon:0,Athens:2},S0=Date.UTC(2026,2,29,1),S1=Date.UTC(2026,9,25,1);
const HOL={Rotterdam:['04-06','04-27','05-14','05-25'],Lisbon:['04-03','05-01','06-04','06-10'],Athens:['03-25','04-10','04-13','05-01','06-01']};
const EV={Lisbon:['2026-04-08T10:00','2026-04-09T12:00'],Athens:['2026-05-20T08:00','2026-05-21T13:00'],Rotterdam:['2026-05-28T14:00','2026-05-29T10:30']};
export const DEPOT={Rotterdam:'Rotterdam',Lisbon:'Lisbon',Athens:'Athens',Madeira:'Lisbon',Crete:'Athens',Texel:'Rotterdam'};
// "local" numbers are wall-clock times stored as if UTC
const L=s=>Date.parse(s+':00Z'),F=t=>new Date(t).toISOString().slice(0,16);
const toUtc=(l,d)=>{const s=l-(OFF[d]+1)*H;return s>=S0&&s<S1?s:l-OFF[d]*H},toLocal=(u,d)=>u+(OFF[d]+(u>=S0&&u<S1?1:0))*H;
const day=t=>Math.floor(t/D)*D;
const wd=(t,d)=>{const x=new Date(t),g=x.getUTCDay();return g>0&&g<6&&!HOL[d].includes(x.toISOString().slice(5,10))};
const nextWd=(t,d,n=1)=>{t=day(t);while(n>0){t+=D;if(wd(t,d))n--}return t};
const between=(a,b,d)=>{let s=0;for(let t=day(a);t<b;t+=D)if(wd(t,d))s+=Math.max(0,Math.min(b,t+18*H)-Math.max(a,t+8*H));return s};
const addWork=(t,h,d)=>{let left=h*H;for(let x=day(t);;x+=D){if(!wd(x,d))continue;const from=Math.max(t,x+8*H),end=x+18*H;if(from>=end)continue;if(end-from>=left)return from+left;left-=end-from}};
const r=x=>Math.floor(x+0.5+1e-9);
const RATE={Economy:[110,95,80],Standard:[160,140,118],Express:[290,250,215]},FUEL={3:14,4:15.5,5:13,6:16},CRED={Economy:1,Standard:2,Express:6};
export function ship(s){const o=DEPOT[s.from],d=DEPOT[s.to],island=d!==s.to;const b=L(s.booked);const cut=(s.contract&&b>=L('2026-06-01T00:00')?16:15)*H;
 let acc; if(wd(b,o)&&b-day(b)<8*H)acc=day(b)+8*H;else if(wd(b,o)&&b-day(b)<=cut)acc=b;else acc=nextWd(b,o)+8*H;
 const from=x=>acc>=L(x+'T00:00');const ad=toLocal(toUtc(acc,o),d);
 const prom=s.service==='Express'?addWork(ad,12+(island?5:0),d):nextWd(ad,d,(s.service==='Standard'?3:6)+(island?1:0))+18*H;
 const div=s.service==='Express'&&from('2026-04-01')?4000:5000;
 const w=s.parcels.map(([kg,l,b2,h])=>Math.ceil(Math.max(kg,l*b2*h/div)*2-1e-9)/2),W=w.reduce((a,x)=>a+x,0),R=RATE[s.service];let f;
 if(s.service==='Economy'&&from('2026-04-15'))f=r(Math.min(W,20)*R[0]+Math.max(0,Math.min(W,60)-20)*R[1]+Math.max(0,W-60)*R[2]);
 else{const c=[];if(W<=20)c.push(W*R[0]);if(W<=60)c.push(Math.max(W,20.5)*R[1]);c.push(Math.max(W,60.5)*R[2]);f=r(Math.min(...c))}
 const raw=f;f=Math.max(f,2000);const net=s.contract?f-r(f*0.12):f;const fuel=r(net*FUEL[new Date(acc).getUTCMonth()+1]/100);
 const isl=island?Math.min(2500,900*w.length):0;const dv=s.declared?Math.max(150,r(s.declared*0.01)):0;const out={accepted:F(acc),promised:F(prom),weight:W,raw,net,invoice:net+fuel+isl+dv};
 if(s.delivered){const dl=L(s.delivered);let late=0,ex=0;if(dl>prom){late=between(prom,dl,d);const [e0,e1]=EV[d].map(L);const a=Math.max(prom,e0),z=Math.min(dl,e1);if(z>a)ex=between(a,z,d)}
  const hrs=Math.ceil((late-ex)/H-1e-9);const n3=from('2026-05-01');let pct=s.service==='Express'&&n3?8:CRED[s.service],cap=n3?(s.contract?60:s.service==='Express'?75:50):50;
  out.lateRaw=late/H;out.excused=ex/H;out.lateHours=hrs;out.credit=s.service!=='Express'&&hrs<=1?0:r(net*Math.min(cap,pct*hrs)/100);out.pct=pct*hrs+'/'+cap;
  let c;if(dl>=L('2026-06-01T00:00'))c=nextWd(dl,d,7);else{c=day(dl)+10*D;if(!wd(c,d))c=nextWd(c,d)}out.claimBy=F(c).slice(0,10)}
 return out}
export const SH={
H1:{service:'Economy',contract:false,from:'Rotterdam',to:'Lisbon',booked:'2026-03-27T15:20',parcels:[[8.2,60,40,30],[6,50,40,24]],delivered:'2026-04-09T15:30'},
H2:{service:'Express',contract:true,from:'Lisbon',to:'Rotterdam',booked:'2026-04-02T14:40',parcels:[[11.3,60,45,40],[3.1,38,30,25]],delivered:'2026-04-08T11:10'},
H3:{service:'Standard',contract:false,from:'Athens',to:'Madeira',booked:'2026-04-02T15:00',parcels:[[9.4,40,40,31],[4,30,30,30],[5.2,45,35,20]],delivered:'2026-04-14T09:01'},
H4:{service:'Express',contract:false,from:'Rotterdam',to:'Crete',booked:'2026-04-30T14:15',parcels:[[21,70,50,50],[18.6,60,60,42]],delivered:'2026-05-08T13:05'},
H5:{service:'Economy',contract:true,from:'Athens',to:'Texel',booked:'2026-04-14T16:10',parcels:[[24.1,80,50,30],[30,60,50,50],[13.3,50,50,30]],delivered:'2026-04-29T09:30'},
H6:{service:'Express',contract:true,from:'Rotterdam',to:'Athens',booked:'2026-05-19T14:55',parcels:[[7.7,55,45,30]],delivered:'2026-05-26T08:20'},
H7:{service:'Standard',contract:true,from:'Lisbon',to:'Texel',booked:'2026-05-22T17:05',parcels:[[19,60,50,40],[33.4,90,60,30],[2,40,30,20],[1.2,30,20,20]],delivered:'2026-06-03T16:40'},
H8:{service:'Standard',contract:false,from:'Athens',to:'Rotterdam',booked:'2026-05-29T15:30',parcels:[[4.3,35,30,20]],declared:12000,delivered:'2026-06-05T18:00'},
H9:{service:'Express',contract:true,from:'Athens',to:'Lisbon',booked:'2026-06-02T15:45',parcels:[[14.6,65,45,24],[2.4,35,25,25]],delivered:'2026-06-08T17:01'},
H10:{service:'Economy',contract:false,from:'Lisbon',to:'Rotterdam',booked:'2026-05-19T09:30',parcels:[[12,60,40,44],[10.6,45,45,30]],delivered:'2026-05-29T11:45'},
H11:{service:'Express',contract:false,from:'Lisbon',to:'Athens',booked:'2026-03-31T15:01',parcels:[[16.1,60,50,26]],delivered:'2026-04-03T12:00'},
H12:{service:'Standard',contract:true,from:'Rotterdam',to:'Crete',booked:'2026-05-13T15:10',parcels:[[41.8,100,60,40],[9.9,60,40,22]],declared:90000,delivered:'2026-05-26T10:59'},
};
if(process.argv[1].endsWith('freight.mjs'))for(const [k,s] of Object.entries(SH))console.log(k,JSON.stringify(ship(s)));
