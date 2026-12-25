// classes -> attributes; s is the scale of the icon, so a line has the same width in every drawing
const LW=1.22;
exports.LW=LW;exports.style=(m,s,fg,bg,soft)=>{const a=(w,f='none',k=fg)=>`fill="${f}" stroke="${k}" stroke-width="${+(w*LW/s).toFixed(2)}"`;
return m.replace(/class="([^"]*)"/g,(_,c)=>({'':a(1),t:a(.74),h:a(.5),m:a(1.75),w:a(1.25),f:`fill="${fg}" stroke="none"`,s:`fill="${soft}" stroke="none"`,b:a(1,bg),bs:a(1,soft),k:`fill="${bg}" stroke="none"`})[c]).replace(/(\d\.\d)00\b/g,'$1').replace(/(\d)\.0\b/g,'$1').replace(/fill="none" /g,'')};
