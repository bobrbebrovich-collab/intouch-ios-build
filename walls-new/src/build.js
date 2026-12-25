// node build.js [names] : wallpapers as tileable SVG and 1332x2880 PNG; --sheet draws every icon large for checking
const {chromium}=require('playwright'),fs=require('fs'),path=require('path');const all=require('./detail');const args=process.argv.slice(2),sheet=args.includes('--sheet'),names=args.filter(a=>a[0]!='-');
const out=path.join(__dirname,'..');const col={light:['#BEBEBE','#FFFFFF','#D9D9D9'],dark:['#3E3E40','#0E0E0F','#29292B']};
const opt={cave:{seed:7},prison:{seed:21},space:{seed:5},egypt:{seed:9},wood:{seed:3,maxBig:5,same:200,holeBig:64,holeSmall:50}};
(async()=>{const b=await chromium.launch();for(const n of(names.length?names:Object.keys(all))){const cfg=all[n];
 const pg=await b.newPage({viewport:{width:sheet?1500:666,height:sheet?1000:1440},deviceScaleFactor:sheet?1:2});pg.on('pageerror',e=>console.log('ERR',e));await pg.setContent('<body style="margin:0"></body>');await pg.addScriptTag({path:path.join(__dirname,'page.js')});
 const o={lw:2.05,zoom:.8,same:150,holeBig:27,holeSmall:11.5,...opt[n],light:col.light,dark:col.dark};
 if(sheet){const S=await pg.evaluate(([n,c,o])=>window.make(n,c,o),[n,cfg,{...o,sheet:1,light:['#555','#fff']}]);
  await pg.setContent('<style>body{margin:0;background:#fff;display:flex;flex-wrap:wrap}div{width:250px;height:236px;font:11px sans-serif}svg{width:238px;height:216px;overflow:visible}</style>'+S.map(i=>`<div><svg stroke-linecap="round" stroke-linejoin="round">${i[1]}</svg><br>${i[0]}</div>`).join(''));await pg.evaluate(()=>document.querySelectorAll('svg').forEach(s=>{const g=s.getBBox();s.setAttribute('viewBox',`${g.x-6} ${g.y-6} ${g.width+12} ${g.height+12}`)}));
  await pg.screenshot({path:process.env.SHEET+'/sheet-'+n+'.png',fullPage:true});await pg.close();continue}
 const r=await pg.evaluate(([n,c,o])=>window.make(n,c,o),[n,cfg,o]);
 await pg.close();await Promise.all(['light','dark'].map(async t=>{fs.writeFileSync(`${out}/${t}-${n}.svg`,r[t]);const q=await b.newPage({viewport:{width:666,height:1440},deviceScaleFactor:2});await q.goto('file://'+path.resolve(out,`${t}-${n}.svg`));await q.screenshot({path:`${out}/${t}-${n}.png`})}));
 console.log(n,'big',r.nb,'all',r.n,r.ms+'ms')}await b.close()})();
