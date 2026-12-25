// Runs in the browser: wobble, masks, packing, SVG assembly.
window.make=(name,cfg,o)=>{const t0=performance.now();
const W=666,H=1440,LW=o.lw,Q=2,GW=W/Q,GH=H/Q;let seed=o.seed;const R=()=>{seed|=0;seed=seed+0x6D2B79F5|0;let t=Math.imul(seed^seed>>>15,1|seed);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296};
const NS='http://www.w3.org/2000/svg',host=document.createElementNS(NS,'svg');document.body.append(host);
const css=s=>`stroke-width:${(LW/s).toFixed(3)}`;
// classes become plain attributes, so any SVG reader shows the same picture
const style=(m,s,fg,bg)=>{const a=(w,f='none',k=fg,x='')=>`fill="${f}" stroke="${k}" stroke-width="${(w/s).toFixed(2)}" ${x}`,J='stroke-linecap="square" stroke-linejoin="miter" stroke-miterlimit="3"';
 return m.replace(/class="([^"]*)"/g,(_,c)=>{c=c.trim();const q=c.includes('q')?.62:1;
 if(c==='g')return `fill="${bg}" stroke="none"`;if(c==='f')return `fill="${fg}" stroke="none"`;if(c==='b')return a(LW,bg);if(c==='t')return a(LW*.74);if(c==='h')return a(LW*.5);if(c==='n')return a(LW*.8,'none',bg);if(c==='m')return a(LW*1.9);if(c==='e')return a(0,'none');
 if(c.startsWith('k1'))return a(9.4*s*q,'none',fg,J);if(c.startsWith('k2'))return a((9.4*s-LW*2.5)*q/1,'none',bg,J+` transform="translate(${(-LW*.32/s).toFixed(2)} ${(-LW*.42/s).toFixed(2)})"`);return a(LW)})};
const wobble=(m,s,A)=>{if(!A)return m;host.innerHTML=`<g>${m}</g>`;let last=null,lastD='';const g=host.firstChild;
 for(const el of [...g.querySelectorAll('path,circle,ellipse,rect')]){const cls=el.getAttribute('class')||'';
  if(cls.startsWith('k2')&&last){el.setAttribute('d',lastD);continue}
  let subs=[];if(el.tagName==='path')subs=el.getAttribute('d').split(/(?=M)/).filter(Boolean);else{const t=el;subs=[null]}
  const ph=R()*99,ph2=R()*99,a0=A/s,knife=cls.startsWith('k');let out='';
  for(const sd of subs){let q=el;if(sd){q=document.createElementNS(NS,'path');q.setAttribute('d',sd)}
   const L=q.getTotalLength();if(sd&&L<14){out+=sd;continue}
   const a=Math.min(a0,L*.005);const closed=!sd||/Z\s*$/i.test(sd);
   if(knife||/^M[^CQAZ]*$/.test(sd||'C')){ // straight cuts keep their corners
    const n=(sd.match(/-?[\d.]+/g)||[]).map(Number);let pts=[];for(let i=0;i<n.length;i+=2)pts.push([n[i]+(R()-.5)*a*1.8,n[i+1]+(R()-.5)*a*1.8]);
    if(/[CQA]/.test(sd)){out+=sd;continue}
    out+='M'+pts.map(p=>p[0].toFixed(1)+' '+p[1].toFixed(1)).join('L')+(closed?'Z':'');continue}
   const N=Math.max(22,Math.round(L/(/^M[^CQA]*$/.test(sd||'C')?2.4:3))),o2=R()*9;let pts=[];
   for(let i=0;i<(closed?N:N+1);i++){const l=L*i/N,p=q.getPointAtLength(l),u=closed?i/N*2*Math.PI:l*.12,k=closed?Math.max(2,Math.round(L/50)):1;
    pts.push([p.x+a*(Math.sin(u*k+ph+o2)*.6+Math.sin(u*k*2+ph2)*.45),p.y+a*(Math.cos(u*k+ph2+o2)*.6+Math.sin(u*k*2+ph)*.45)])}
   out+='M'+pts.map(p=>p[0].toFixed(1)+' '+p[1].toFixed(1)).join('L')+(closed?'Z':'')}
  const np=document.createElementNS(NS,'path');np.setAttribute('class',cls);np.setAttribute('d',out);if(el.getAttribute('transform'))np.setAttribute('transform',el.getAttribute('transform'));el.replaceWith(np);last=np;lastD=out}
 return new XMLSerializer().serializeToString(g).replace(/ xmlns="[^"]*"/g,'').replace(/^<g>|<\/g>$/g,'')};
const cv=document.createElement('canvas'),cx=cv.getContext('2d',{willReadFrequently:true});
const raster=async(m,s,rot,box)=>{host.innerHTML=`<g>${m}</g>`;const b=host.firstChild.getBBox(),mx=b.x+b.width/2,my=b.y+b.height/2,r=Math.ceil(Math.hypot(b.width,b.height)*s/2+8),n=Math.ceil(2*r/Q)+2;
 const svg=`<svg xmlns="${NS}" width="${n}" height="${n}" viewBox="${-n*Q/2} ${-n*Q/2} ${n*Q} ${n*Q}" stroke-linecap="round" stroke-linejoin="round"><g transform="rotate(${rot}) scale(${s}) translate(${-mx} ${-my})">${style(m,s,'#000','#000')}${box?`<rect x="${b.x}" y="${b.y}" width="${b.width}" height="${b.height}"/>`:''}</g></svg>`;
 const im=new Image;im.src='data:image/svg+xml,'+encodeURIComponent(svg);await im.decode();cv.width=cv.height=n;cx.drawImage(im,0,0);const d=cx.getImageData(0,0,n,n).data;
 const on=new Uint8Array(n*n);for(let i=0;i<n*n;i++)on[i]=d[i*4+3]>60?1:0;
 const out=new Uint8Array(n*n),st=[0];out[0]=1;while(st.length){const i=st.pop(),x=i%n;for(const j of[x?i-1:-1,x<n-1?i+1:-1,i-n,i+n])if(j>=0&&j<n*n&&!out[j]&&!on[j]){out[j]=1;st.push(j)}}
 const edge=[],inner=[],all=[];for(let y=1;y<n-1;y++)for(let x=1;x<n-1;x++){const i=y*n+x;if(out[i])continue;const p=[x-n/2|0,y-n/2|0];all.push(p);if(out[i-1]||out[i+1]||out[i-n]||out[i+n])edge.push(p);else if(x%4==0&&y%4==0)inner.push(p)}
 return{mx,my,edge:edge.filter((_,i)=>i%2==0),inner,all}};
const D=new Float32Array(GW*GH).fill(1e6);
const md=(a,n)=>((a%n)+n)%n;
const relax=()=>{for(let k=0;k<2;k++){for(let y=0;y<GH;y++)for(let x=0;x<GW;x++){const i=y*GW+x,u=md(y-1,GH)*GW,l=md(x-1,GW),r=md(x+1,GW);D[i]=Math.min(D[i],D[y*GW+l]+1,D[u+x]+1,D[u+l]+1.41,D[u+r]+1.41)}
 for(let y=GH-1;y>=0;y--)for(let x=GW-1;x>=0;x--){const i=y*GW+x,u=md(y+1,GH)*GW,l=md(x-1,GW),r=md(x+1,GW);D[i]=Math.min(D[i],D[y*GW+r]+1,D[u+x]+1,D[u+l]+1.41,D[u+r]+1.41)}}};
const placed=[];const tor=(a,b,n)=>{const d=Math.abs(a-b)%n;return Math.min(d,n-d)};
const vars={};const place=async(ic,mode,gap,hole)=>{const V=vars[ic[0]]||(vars[ic[0]]=[]),vi=R()*(mode==='s'?4:3)|0;if(!V[vi]){const s=ic[1]*o.zoom*(mode==='s'?.9+R()*.25:.96+R()*.1),rot=(R()*2-1)*cfg.tilt,m=wobble(ic[2],s,cfg.wob);V[vi]={s,rot,m,r:await raster(m,s,rot,ic[4]==='box')}}const{s,rot,m,r}=V[vi],g=gap/Q;let best=null;const quick=[];for(let k=0;k<14;k++)quick.push(r.edge[(k*r.edge.length/14)|0]);const st=mode==='s'?2:3,ox=R()*st|0,oy=R()*st|0;
 const w=hole?hole.w:0;for(let yy=hole?hole.y-w:oy;yy<(hole?hole.y+w+1:GH);yy+=st)for(let xx=hole?hole.x-w:ox;xx<(hole?hole.x+w+1:GW);xx+=st){const y=md(yy,GH),x=md(xx,GW);if(D[y*GW+x]<g)continue;let ok=1,sum=0;for(const p of quick)if(D[md(y+p[1],GH)*GW+md(x+p[0],GW)]<g){ok=0;break}if(!ok)continue;
  for(const p of r.edge){const v=D[md(y+p[1],GH)*GW+md(x+p[0],GW)];if(v<g){ok=0;break}sum+=Math.min(v,40)}if(!ok)continue;
  for(const p of r.inner)if(D[md(y+p[1],GH)*GW+md(x+p[0],GW)]<g){ok=0;break}if(!ok)continue;
  let sc=sum/r.edge.length;if(hole&&hole.mid)sc=-r.edge.reduce((a,p)=>Math.min(a,D[md(y+p[1],GH)*GW+md(x+p[0],GW)]),99)*2+Math.hypot(xx-hole.x,yy-hole.y)*.15;let near=1e9;for(const q of placed){const d=Math.hypot(tor(q.x,x,GW),tor(q.y,y,GH));if(q.n===ic[0])near=Math.min(near,d)}
  if(mode==='a'){sc=-Math.min(...placed.filter(q=>q.a).map(q=>Math.hypot(tor(q.x,x,GW),tor(q.y,y,GH))),200)}
  if(near<(mode==='s'?45:190))sc+=(mode==='s'?6:60)*(1-near/(mode==='s'?45:190))+ (mode==='s'?0:20);
  sc+=R()*(mode==='s'?3:.8);if(!best||sc<best.sc)best={sc,x,y,near}}
 if(!best||(mode==='b'&&best.near<(hole&&hole.same||o.same)))return false;
 for(const p of r.all)D[md(best.y+p[1],GH)*GW+md(best.x+p[0],GW)]=0;relax();
 placed.push({n:ic[0],x:best.x,y:best.y,s,rot,m,mx:r.mx,my:r.my,r:Math.max(...r.edge.map(p=>Math.hypot(...p)))*Q,a:mode==='a'});return true};
const sh=a=>{a=[...a];for(let i=a.length-1;i>0;i--){const j=R()*(i+1)|0;[a[i],a[j]]=[a[j],a[i]]}return a};
if(o.sheet){const out=[...cfg.big,...cfg.small].map(i=>[i[0],style(wobble(i[2],i[1]*o.zoom,cfg.wob),i[1]*o.zoom,...o.light)]);host.remove();return out}
return (async()=>{
 const anchors=cfg.big.filter(i=>i[4]&&i[4]!=='box');for(const a of anchors)for(let k=0;k<(a[3]||1);k++)await place(a,'a',cfg.gap);
 const rest=cfg.big.filter(i=>(!i[4]||i[4]==='box')&&i[3]);let bag=[];const max=1;for(let k=0;k<max;k++)bag.push(...sh(rest.filter(i=>i[3]>k)));
 for(const ic of bag){if(o.maxBig&&placed.length>=o.maxBig)break;await place(ic,'b',cfg.gap)}
 // then the deepest hole again and again, until every hole is smaller than a drawing
 const skip=new Uint8Array(GW*GH),deep=()=>{let b=0,k=0;for(let i=0;i<D.length;i++)if(!skip[i]&&D[i]>b){b=D[i];k=i}return{d:b,x:k%GW,y:k/GW|0}};
 const ban=(h,q)=>{for(let y=-q;y<=q;y++)for(let x=-q;x<=q;x++)if(x*x+y*y<=q*q)skip[md(h.y+y,GH)*GW+md(h.x+x,GW)]=1};
 const count={};placed.forEach(q=>count[q.n]=(count[q.n]||0)+1);
 for(let k=0;k<320;k++){const h=deep();if(h.d*Q<o.holeBig)break;let ok=false;const c=rest.map(i=>[i,(count[i[0]]||0)/i[3]+R()*.8]).sort((a,b)=>a[1]-b[1]).slice(0,h.d*Q>70?14:22);
  for(const[ic]of c)if(ok=await place(ic,'b',cfg.gap,{x:h.x,y:h.y,w:cfg.grain?14:Math.min(34,h.d+6|0),mid:cfg.grain,same:o.same*.8})){count[ic[0]]=(count[ic[0]]||0)+1;break}
  if(!ok)ban(h,11)}
 const nb=placed.length;skip.fill(0);let last='';
 for(let k=0;k<900;k++){const h=deep();if(h.d*Q<o.holeSmall)break;let ok=false;for(const ic of sh(cfg.small).slice(0,8)){if(ic[0]===last)continue;if(ok=await place(ic,'s',cfg.gap*(cfg.grain?1.3:.95),{x:h.x,y:h.y,w:6,mid:1})){last=ic[0];break}}if(!ok)ban(h,3)}
 const body=(fg,bg)=>{let b='';for(const q of placed){const X=q.x*Q,Y=q.y*Q,inner=style(q.m,q.s,fg,bg);for(const dx of[-W,0,W])for(const dy of[-H,0,H]){const x=X+dx,y=Y+dy;if(x+q.r<0||x-q.r>W||y+q.r<0||y-q.r>H)continue;b+=`<g transform="translate(${x} ${y}) rotate(${q.rot.toFixed(1)}) scale(${q.s.toFixed(3)}) translate(${(-q.mx).toFixed(1)} ${(-q.my).toFixed(1)})">${inner}</g>\n`}}return b};
 let grain='';if(cfg.grain){const kn=[[150,250,1],[520,640,1.15],[210,1010,.9],[560,1240,.8]],T=2*Math.PI;const f=(x,y)=>{let X=x+9*Math.sin(T*y/H+x*T/W)+5*Math.sin(T*3*y/H+2*x*T/W)+2.2*Math.sin(T*7*y/H+x*T/W*3);for(const[a,b,z]of kn){let dx=x-a;dx-=Math.round(dx/W)*W;let dy=y-b;dy-=Math.round(dy/H)*H;X+=Math.sign(dx||1)*26*z*Math.exp(-((dy/(62*z))**2))*Math.exp(-Math.abs(dx)/(46*z))}return X};
  const seg=(pts)=>{let on=false,cur='',n=0,out='';const fl=()=>{if(n>5)out+=cur;cur='';n=0;on=false};for(const[x,y]of pts){const v=D[md(Math.round(y/Q),GH)*GW+md(Math.round(x/Q),GW)]*Q;if(v>5.5){cur+=(on?'L':'M')+x.toFixed(1)+' '+y.toFixed(1);on=true;n++}else fl()}fl();return out};
  const N=56;for(let i=0;i<N;i++){const x0=(i+.5)*W/N;let gaps=[];if(i%3==1){const g0=R()*H;gaps=[[g0,g0+160+R()*260]]}const pts=[];for(let y=0;y<=H;y+=5){pts.push([f(x0,y),y])}
   for(const dx of[-W,0,W]){let run=[];for(const p of pts){const cutit=gaps.some(g=>(p[1]>g[0]&&p[1]<g[1])||(p[1]+H>g[0]&&p[1]+H<g[1]));const x=p[0]+dx;if(cutit||x<-4||x>W+4){if(run.length)grain+=seg(run);run=[]}else run.push([x,p[1]])}if(run.length)grain+=seg(run)}}
  for(const[a,b,z]of kn)for(const k of[.3,.62,1]){const pts=[];for(let t=0;t<=60;t++){const u=t/60*T;pts.push([a+9*Math.sin(T*b/H+a*T/W)+20*z*k*Math.cos(u)*(1+.06*Math.sin(3*u)),b+44*z*k*Math.sin(u)])}grain+=seg(pts)}}
 const svg=(fg,bg,gr)=>`<svg xmlns="${NS}" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" stroke-linecap="round" stroke-linejoin="round"><rect width="${W}" height="${H}" fill="${bg}"/>${grain?`<path d="${grain}" fill="none" stroke="${gr}" stroke-width="${(LW*.68).toFixed(2)}"/>`:''}\n${body(fg,bg)}</svg>`;
 host.remove();if(o.probe)return{ms:0};return{ms:performance.now()-t0|0,light:svg(...o.light),dark:svg(...o.dark),nb,n:placed.length}})()};
