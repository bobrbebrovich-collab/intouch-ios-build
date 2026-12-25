# python3 -I apply.py page.html new.html : puts the new patterns into the InTouch page in place of the old ones, colours and names stay
import sys,re,json,base64,os,math
here=os.path.dirname(os.path.abspath(__file__));s=open(sys.argv[1],encoding='utf8').read();start=len(s)
T={n[:-5]:json.load(open(f'{here}/out/{n}')) for n in os.listdir(here+'/out')}
old=json.load(open(here+'/old-icons.json'))
b64=lambda v:'url("data:image/svg+xml;base64,'+base64.b64encode(v.encode()).decode()+'")'
def big(v,w,h,k=3):return v.replace(f'width="{w}" height="{h}" viewBox',f'width="{w*k}" height="{h*k}" viewBox',1)
def tint(n,c,o):return T[n]['tint'].replace('@C',c).replace('@O',str(o))
def swap(var,vals):
    global s
    pat=re.compile(re.escape(var)+r':\s*url\("?data:image/svg\+xml;base64,[A-Za-z0-9+/=]+"?\)');m=list(pat.finditer(s));assert len(m)==len(vals),(var,len(m))
    for x,v in reversed(list(zip(m,vals))):s=s[:x.start()]+var+':'+b64(v)+s[x.end():]
swap('--it-classic326',[tint('chat','#adadad',.82),tint('chat','#595959',.82)])
for i,n in enumerate(['sea','space','summer','travel','garden','music']):swap(f'--it-pattern-{i}',[tint(n,old[n]['color'],.23),T[n]['dark']])
swap('--it-drawing',[tint('trip',old['trip']['color'],.22),T['trip']['dark']])
for i,n in {0:'sweet',1:'magic',2:'garden2',3:'space2',4:'sea2',5:'pets',7:'tale'}.items():
    t=T[n];swap(f'--art291-{i}',[big(tint(n,'#121129',.365),t['w'],t['h']),big(t['dark'],t['w'],t['h'])])
swap('--it-art-0',[tint('mini','#346349',.24),T['mini']['dark']])
swap('--it-home',[tint('mini','#978678',.3),tint('mini','#4a6159',.42)])
# wall 30 was a blurred picture
for c,o,g in (('#a08f78',.3,'#eee6d8'),('#7d97a3',.34,'#111b21')):
    s,n=re.subn(r'--it-classic-chat:url\("?data:image/jpeg;base64,[A-Za-z0-9+/=]+"?\) center / cover no-repeat '+g,lambda m:'--it-classic-chat:'+b64(tint('mix',c,o) if g=='#eee6d8' else tint('mix',c,o).replace('</defs>','</defs><rect width="408" height="528" fill="'+g+'"/>'))+' center top / 408px 528px repeat'+(' '+g if g=='#eee6d8' else ''),s);assert n==1,g
# waves: three crests of fine lines, with a curl of foam and drops; hexagons: cubes with inner edges and a star
def line(w,h,body,c,o,bg=''):return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{bg}<g fill="none" stroke="{c}" stroke-linecap="round" stroke-linejoin="round" opacity="{o}">{body}</g></svg>'
def waves():
    r=36;out=[]
    for row in range(-1,5):
        for col in range(-1,4):
            x=col*2*r+(r if row%2 else 0);y=row*r/2+r
            # a scale shows only above the two scales in front of it
            for k,q in enumerate((36,29.5,23,16.5,10)):
                a=[]
                for t in range(0,181,3):
                    u=math.radians(180-t);px=x+q*math.cos(u);py=y-q*math.sin(u)
                    hid=any(math.hypot(px-(x+d),py-(y+e))<r-.01 for d,e in((-r,r/2),(r,r/2),(0,r)))
                    a.append(None if hid else (round(px,1),round(py,1)))
                seg='';on=False
                for p in a:
                    if p is None:on=False;continue
                    seg+=('L' if on else 'M')+f'{p[0]} {p[1]}';on=True
                if seg:out.append(f'<path d="{seg}" stroke-width="{1.3 if k==0 else .8}"/>')
            out.append(f'<circle cx="{x}" cy="{y-r+r/2-14}" r="0"/>')
    return ''.join(o for o in out if 'r="0"' not in o)
def cubes():
    w,h=56,97;R=h/3;out=[]
    def pt(x,y,q,a):return f'{x+q*math.sin(math.radians(a)):.1f} {y-q*math.cos(math.radians(a)):.1f}'
    for x,y in((0,0),(w,0),(w/2,R*1.5),(0,h),(w,h)):
        hexa=lambda q:'M'+'L'.join(pt(x,y,q,a) for a in range(0,360,60))+'Z'
        out.append(f'<path d="{hexa(R)}" stroke-width="1.1"/><path d="{hexa(R*.72)}" stroke-width=".7"/>')
        out.append('<path stroke-width=".7" d="'+''.join(f'M{pt(x,y,R*.72,a)}L{pt(x,y,R,a)}' for a in range(0,360,60))+'"/>')
        out.append('<path stroke-width="1" d="M'+'L'.join(pt(x,y,R*(.6 if i%2==0 else .24),i*30) for i in range(12))+'Z"/>')
        out.append('<path stroke-width=".6" d="'+''.join(f'M{x:.1f} {y:.1f}L{pt(x,y,R*.6,a)}' for a in range(0,360,60))+'"/>')
    return f'{w}',f'{h}',''.join(out)
blk='<rect width="100%" height="100%" fill="#000"/>'
swap('--it-art-1',[line(72,36,waves(),'#38557b',.2),line(72,36,waves(),'#fff',1,blk)])
w,h,c=cubes();swap('--it-art-2',[line(w,h,c,'#8b5636',.24),line(w,h,c,'#fff',1,blk)])
# ready pictures of the tiles
th=f'{here}/thumbs/all.json'
if os.path.exists(th):
    t=json.load(open(th));n=0
    for k,v in t.items():
        d,i=k.split('-');sel=('html.itx-dark' if d=='d' else 'html:not(.itx-dark)')+f' body #app#app#app#app .wallgrid .t431-{i}{{background:url(data:image/webp;base64,'
        assert s.count(sel)==1,sel;a=s.index(sel)+len(sel);e=s.index(')',a);s=s[:a]+v+s[e:];n+=1
    print('thumbs',n)
open(sys.argv[2],'w',encoding='utf8').write(s);print('page',start,'->',len(s))
