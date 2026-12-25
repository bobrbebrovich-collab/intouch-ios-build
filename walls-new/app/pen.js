// Drawing helpers. Classes: '' line, t thin, h hairline, m thick, f solid, s soft tone, b line over ground, bs line over soft tone, k ground only
let id=0;
const P=(d,c='')=>`<path class="${c}" d="${d}"/>`,C=(x,y,r,c='')=>`<circle class="${c}" cx="${x}" cy="${y}" r="${r}"/>`,E=(x,y,a,b,c='',r=0)=>`<ellipse class="${c}" cx="${x}" cy="${y}" rx="${a}" ry="${b}"${r?` transform="rotate(${r} ${x} ${y})"`:''}/>`,
R=(x,y,w,h,r=0,c='')=>`<rect class="${c}" x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}"/>`,
G=(m,t)=>`<g transform="${t}">${m}</g>`,rot=(n,x,y,m,a0=0,span=360)=>Array.from({length:n},(_,i)=>G(m,`rotate(${+(a0+span*i/n).toFixed(1)} ${x} ${y})`)).join(''),
mir=(m,x=50)=>m+G(m,`matrix(-1 0 0 1 ${2*x} 0)`),flip=(m,x=50)=>G(m,`matrix(-1 0 0 1 ${2*x} 0)`),
clip=(d,m)=>{const i='c'+(++id);return `<clipPath id="${i}"><path d="${d}"/></clipPath><g clip-path="url(#${i})">${m}</g>`},
// n parallel lines whose starts run from (x,y) by (sx,sy) and which go by (dx,dy)
hat=(n,x,y,sx,sy,dx,dy,c='h')=>P(Array.from({length:n},(_,i)=>`M${+(x+sx*i).toFixed(1)} ${+(y+sy*i).toFixed(1)}l${dx} ${dy}`).join(''),c),
dots=(a,r=1.3,c='f')=>a.map(([x,y,q])=>C(x,y,q||r,c)).join(''),
spark=(x,y,r,c='f')=>P(`M${x} ${y-r}Q${x+r*.16} ${y-r*.16} ${x+r} ${y}Q${x+r*.16} ${y+r*.16} ${x} ${y+r}Q${x-r*.16} ${y+r*.16} ${x-r} ${y}Q${x-r*.16} ${y-r*.16} ${x} ${y-r}Z`,c),
star=(x,y,r,q=.45,n=5,a=-90)=>'M'+Array.from({length:n*2},(_,i)=>{const t=(a+180*i/n)*Math.PI/180,u=i%2?r*q:r;return (x+u*Math.cos(t)).toFixed(1)+' '+(y+u*Math.sin(t)).toFixed(1)}).join('L')+'Z',
heart=(x,y,w)=>{const u=w/20;return `M${x} ${y+9*u}C${x-6*u} ${y+4*u} ${x-10*u} ${y} ${x-10*u} ${y-4*u}C${x-10*u} ${y-9*u} ${x-3*u} ${y-10*u} ${x} ${y-5*u}C${x+3*u} ${y-10*u} ${x+10*u} ${y-9*u} ${x+10*u} ${y-4*u}C${x+10*u} ${y} ${x+6*u} ${y+4*u} ${x} ${y+9*u}Z`};
module.exports={P,C,E,R,G,rot,mir,flip,clip,hat,dots,spark,star,heart};
