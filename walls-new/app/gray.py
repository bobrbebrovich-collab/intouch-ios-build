# python3 gray.py : the five grey drawings (../light-*.svg) made small for the page -> out-gray/<name>.b64 (deflate, base64)
# One neutral copy serves both themes: black paper, #414141 line; the page colours it with blend modes.
import re,zlib,base64,os
H=os.path.dirname(os.path.abspath(__file__));O=H+'/out-gray';os.makedirs(O,exist_ok=True)
C={'#BEBEBE':'#414141','#FFFFFF':'#000','#D9D9D9':'#262626'}
def thin(p,t):
    if len(p)<3:return p
    keep=[False]*len(p);keep[0]=keep[-1]=True;st=[(0,len(p)-1)]
    while st:
        a,b=st.pop();(x0,y0),(x1,y1)=p[a],p[b];dx,dy=x1-x0,y1-y0;L=(dx*dx+dy*dy)**.5;m=0;k=0
        for i in range(a+1,b):
            x,y=p[i];d=abs((x-x0)*dy-(y-y0)*dx)/L if L>1e-6 else ((x-x0)**2+(y-y0)**2)**.5
            if d>m:m,k=d,i
        if m>t:keep[k]=True;st+=[(a,k),(k,b)]
    return [q for q,k in zip(p,keep) if k]
f=lambda v:('%.1f'%v).rstrip('0').rstrip('.').replace('-0.','-.') if abs(v)>=.05 else '0'
def path(m,t=.3):
    d=m[1]
    if re.search('[^MLZ0-9. -]',d):return m[0]
    o=''
    for s in re.findall(r'M[^M]*',d):
        z=s.rstrip().endswith('Z');v=list(map(float,re.findall(r'-?[\d.]+',s)));p=list(zip(v[::2],v[1::2]))
        if z and len(p)>3:h=len(p)//2;p=thin(p[:h+1],t)+thin(p[h:]+p[:1],t)[1:-1]
        else:p=thin(p,t)
        q=[(round(x*5),round(y*5)) for x,y in p];g=lambda v:f(v/5)
        j=lambda u,v:u+(v if v[0]=='-' else ' '+v)
        o+='M'+j(g(q[0][0]),g(q[0][1]))+('l' if len(q)>1 else 'h0');r=''
        for (x0,y0),(x1,y1) in zip(q,q[1:]):w=j(g(x1-x0),g(y1-y0));r+=w if not r or w[0]=='-' else ' '+w
        o+=r+('Z' if z else '')
    return ' d="'+o+'"'
T=0
for n in ('cave','prison','space','egypt','wood'):
    s=open(f'{H}/../light-{n}.svg').read()
    for a,b in C.items():s=s.replace(a,b)
    assert not re.search('#(?!000|414141|262626)',s),n
    r=re.sub(r' d="([^"]*)"',path,s).replace('  ',' ').replace('>\n<','><');open(f'{O}/{n}.svg','w').write(r)
    c=zlib.compressobj(9,zlib.DEFLATED,15,9);z=c.compress(r.encode())+c.flush();b=base64.b64encode(z).decode();open(f'{O}/{n}.b64','w').write(b);T+=len(b);print(n,len(s)>>10,'->',len(r)>>10,'packed',len(b)>>10)
print('all',T>>10,'KB')
