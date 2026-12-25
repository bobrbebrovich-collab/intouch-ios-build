# python3 -I apply-gray.py page.html new.html : adds the five grey wallpapers (89-93) to the InTouch page
import sys,os,json
H=os.path.dirname(os.path.abspath(__file__));s=open(sys.argv[1],encoding='utf8').read();start=len(s)
W={89:('cave','Пещера','Cave'),90:('prison','Тюрьма','Prison'),91:('space','Звёзды','Stars'),92:('egypt','Египет','Egypt'),93:('wood','Дерево','Wood')}
assert 'gray445' not in s,'already there'
def put(a,b):
    global s
    assert s.count(a)==1,(s.count(a),a[:80]);s=s.replace(a,b)
names=json.dumps({i:v[1:] for i,v in W.items()},ensure_ascii=False);art=json.dumps({i:open(f'{H}/out-gray/{v[0]}.b64').read() for i,v in W.items()})
a="for(const i of sceneIds300)walls[i]='var(--it-photo-'+i+')';"
put(a,a+"""
// Grey drawings. Each lies here packed, once for both themes, and is drawn at the sharpness of this screen when it is first shown; the bubbles are those of wallpaper 1.
const names445="""+names+""",ids445=Object.keys(names445).map(Number),art445="""+art+""",drawn445={};
for(const i of ids445)walls[i]='var(--it-gray-'+i+',linear-gradient(#000,#000)) center top / 400px auto repeat';
function gray445(i){
 if(!art445[i]||drawn445[i])return;drawn445[i]=true;
 (async()=>{
  const data=atob(art445[i]),bytes=new Uint8Array(data.length);for(let k=0;k<data.length;k++)bytes[k]=data.charCodeAt(k);
  const w=Math.round(400*Math.min(3,Math.max(2,devicePixelRatio||1))),h=Math.round(w*1440/666);
  const text=(await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate'))).text()).replace('width="666" height="1440"','width="'+w+'" height="'+h+'"');
  const from=URL.createObjectURL(new Blob([text],{type:'image/svg+xml'}));
  try{
   const img=new Image();await new Promise((ok,no)=>{img.onload=ok;img.onerror=no;img.src=from});
   const cv=document.createElement('canvas');cv.width=w;cv.height=h;cv.getContext('2d').drawImage(img,0,0,w,h);
   const blob=await new Promise(ok=>cv.toBlob(ok,'image/png'));if(!blob)throw 0;const url=URL.createObjectURL(blob);
   const ready=new Image();ready.src=url;await ready.decode().catch(()=>{});
   document.documentElement.style.setProperty('--it-gray-'+i,'url("'+url+'")');cv.width=0;
  }finally{URL.revokeObjectURL(from)}
 })().catch(()=>{setTimeout(()=>{drawn445[i]=false},3000)});
}""")
put("function wallpaperTone(i){return ","function wallpaperTone(i){if(art445[i]){gray445(i);return 'it-tone-1 itgray-'+i}return ")
put("content.classList.add('chat',wallpaperTone(db.prefs.wallpaper));","content.classList.add('chat',...wallpaperTone(db.prefs.wallpaper).split(' '));")
a=" if(scenes300[i])return scenes300[i][itxLanguage==='ru'?0:1];";put(a," if(names445[i])return 'InTouch · '+names445[i][itxLanguage==='ru'?0:1];\n"+a)
put("const all444=[1,0,17,","const all444=[1,...ids445,0,17,")
put('"88":""};\n// A pattern that the person','"88":"",'+','.join(f'"{i}":""' for i in W)+'};\n// A pattern that the person')
box=":is(#content,.hs-copy-content,.itx-motion-content,.wallpreview).chat"
css='<style id="it445">'
for i in W:
    v=f'var(--it-gray-{i},linear-gradient(#000,#000)) center top / 400px auto repeat'
    css+=f"html body #app#app#app#app#app#app {box}.itgray-{i}{{background:linear-gradient(#fff,#fff),{v}!important;background-blend-mode:difference,normal!important}}"
    css+=f"html.itx-dark body #app#app#app#app#app#app {box}.itgray-{i}{{background:linear-gradient(#0e0e0f,#0e0e0f),linear-gradient(#c7c7c7,#c7c7c7),{v}!important;background-blend-mode:screen,multiply,normal!important}}"
th=f'{H}/thumbs/gray.json'
if os.path.exists(th):
    t=json.load(open(th))
    for i in W:
        for d,q in(('d','html.itx-dark'),('l','html:not(.itx-dark)')):css+=f"{q} body #app#app#app#app .wallgrid .t431-{i}{{background:url(data:image/webp;base64,{t[f'{d}-{i}']}) center/cover no-repeat!important;background-blend-mode:normal!important}}"
put('<style id="it433">',css+'</style><style id="it433">')
open(sys.argv[2],'w',encoding='utf8').write(s);print('page',start,'->',len(s),'bytes',os.path.getsize(sys.argv[2]),'left',16*2**20-os.path.getsize(sys.argv[2]))
