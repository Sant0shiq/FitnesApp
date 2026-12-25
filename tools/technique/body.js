const fs=require('fs');const D=process.env.BODY_DIST;
const front=require(D+'/assets/bodyFront.js').bodyFront, back=require(D+'/assets/bodyBack.js').bodyBack;
const w=fs.readFileSync(D+'/components/SvgMaleWrapper.js','utf8');
const outl=[...w.matchAll(/d="(M [^"]+)"/g)].map(m=>m[1]);
const BASE='#59617a', PRI='#ff3b30', SEC='#ff9f0a', HEAD='#7a8197', LINE='#8a92aa';
function side(parts, list, hl){let s='';for(const p of parts){if(p.slug==='hair'&&list==='front')continue;
  const c=(p.slug==='head'||p.slug==='hair')?HEAD:(hl[p.slug]||BASE);
  for(const k of ['left','right','common'])for(const d of (p.path?.[k]||[]))s+=`<path d="${d}" fill="${c}"/>`;}return s;}
module.exports=function svg(hl){ // hl: {front:{slug:color}, back:{...}}
 return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1448 1448">`+
 `<path d="${outl[0]}" fill="none" stroke="${LINE}" stroke-width="3"/>`+side(front,'front',hl.front)+
 `<path d="${outl[1]}" fill="none" stroke="${LINE}" stroke-width="3"/>`+side(back,'back',hl.back)+`</svg>`;};
module.exports.PRI=PRI;module.exports.SEC=SEC;
