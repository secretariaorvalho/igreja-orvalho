// Pure draft generator. No persistence, authorization or publication here.
export function validate(people, links) {
 const ids=new Map(people.map(p=>[p.id,p.gender]));
 if(ids.size!==people.length || people.some(p=>!["Masculino","Feminino"].includes(p.gender)||typeof p.id!=="string"||!p.id)) throw Error("Participantes inválidos");
 const out=new Set(), incoming=new Set();
 for(const {from,to} of links){
  if(!ids.has(from)||!ids.has(to)||from===to||ids.get(from)!==ids.get(to)||out.has(from)||incoming.has(to)) throw Error("Vínculo inválido");
  out.add(from);incoming.add(to);
 }
 for(const p of people){const n=people.filter(q=>q.gender===p.gender).length;if(n>=2?(!out.has(p.id)||!incoming.has(p.id)):(out.has(p.id)||incoming.has(p.id)))throw Error("Distribuição incompleta");}
 return true;
}
export function generate(people, random=Math.random){
 validate(people,[] .concat(...["Masculino","Feminino"].map(g=>{const a=people.filter(p=>p.gender===g);return a.length<2?[]:a.map((p,i)=>({from:p.id,to:a[(i+1)%a.length].id}));})));
 const links=[],waiting=[];
 for(const g of ["Masculino","Feminino"]){
  const a=people.filter(p=>p.gender===g).map(p=>p.id);
  for(let i=a.length-1;i>0;i--){const j=Math.floor(random()*(i+1));[a[i],a[j]]=[a[j],a[i]];}
  if(a.length===1)waiting.push(a[0]);
  if(a.length>=2)a.forEach((from,i)=>links.push({from,to:a[(i+1)%a.length]}));
 }
 validate(people,links);return {links,waiting};
}
export function reconcile(previous, links, next){
 validate(previous,links);
 // Keep surviving cycles; bridge removals, then insert newcomers into an existing edge.
 const keep=new Set(next.map(p=>p.id)), old=new Map(previous.map(p=>[p.id,p.gender]));
 const result=[],waiting=[];
 for(const g of ["Masculino","Feminino"]){
  const ids=next.filter(p=>p.gender===g).map(p=>p.id), allowed=new Set(ids);
  if(ids.length<2){waiting.push(...ids);continue;}
  const edges=new Map(links.filter(e=>old.get(e.from)===g).map(e=>[e.from,e.to]));
  const retained=ids.filter(id=>old.get(id)===g);
  const group=[];
  for(const id of retained){
   let to=edges.get(id),steps=0;
   while(to&&!allowed.has(to)&&steps++<previous.length)to=edges.get(to);
   if(to&&to!==id&&allowed.has(to))group.push({from:id,to});
  }
  const covered=new Set(group.map(e=>e.from));
  const pending=ids.filter(id=>!covered.has(id));
  if(!group.length){ids.forEach((from,i)=>group.push({from,to:ids[(i+1)%ids.length]}));}
  else for(const id of pending){const edge=group[0],to=edge.to;edge.to=id;group.push({from:id,to});}
  result.push(...group);
 }
 validate(next,result);return {links:result,waiting};
}

/** Restore the prior graph from its published edges, retaining surviving same-gender cycles.
 * Removed people need no personal data; walk through them to reconnect surviving neighbors.
 */
export function reconcilePublished(links,next){
 const ids=new Map(next.map(p=>[p.id,p.gender]));
 const edges=new Map(), incoming=new Set();
 for(const {from,to} of links){
  if(typeof from!=="string"||typeof to!=="string"||from===to||edges.has(from)||incoming.has(to))throw Error("Rede publicada inválida");
  edges.set(from,to);incoming.add(to);
 }
 for(const id of edges.keys())if(!incoming.has(id))throw Error("Rede publicada incompleta");
 const result=[],waiting=[];
 for(const gender of ["Masculino","Feminino"]){
  const current=next.filter(p=>p.gender===gender).map(p=>p.id),allowed=new Set(current);
  if(current.length<2){waiting.push(...current);continue;}
  const group=[];
  for(const from of current){
   let to=edges.get(from),steps=0;
   while(to&&!allowed.has(to)&&steps++<edges.size)to=edges.get(to);
   if(to&&to!==from&&allowed.has(to))group.push({from,to});
  }
  const covered=new Set(group.map(e=>e.from)),pending=current.filter(id=>!covered.has(id));
  if(!group.length)current.forEach((from,i)=>group.push({from,to:current[(i+1)%current.length]}));
  else if(pending.length){
   const edge=group[0],oldTo=edge.to;edge.to=pending[0];
   pending.forEach((from,i)=>group.push({from,to:pending[i+1]??oldTo}));
  }
  result.push(...group);
 }
 validate(next,result);return {links:result,waiting};
}

// Count only eligible people with both valid same-gender published links.
export function prayerCoverage(people,links){
 const ids=new Map(people.map(p=>[p.id,p.gender]));
 const incoming=new Map(),outgoing=new Map();
 for(const {from,to} of links){if(from===to||!ids.has(from)||!ids.has(to)||ids.get(from)!==ids.get(to))continue;outgoing.set(from,(outgoing.get(from)||0)+1);incoming.set(to,(incoming.get(to)||0)+1);}
 const missing=people.filter(p=>incoming.get(p.id)!==1||outgoing.get(p.id)!==1);
 return {missing,total:missing.length,men:missing.filter(p=>p.gender==='Masculino').length,women:missing.filter(p=>p.gender==='Feminino').length};
}

/** Redistribute one gender; preserve every valid link in the other group. */
export function redistributeGender(people,links,gender,random=Math.random){
 if(!['Masculino','Feminino'].includes(gender))throw Error('Gênero inválido');
 const target=people.filter(p=>p.gender===gender), other=people.filter(p=>p.gender!==gender), ids=new Set(other.map(p=>p.id));
 const unchanged=links.filter(e=>ids.has(e.from)&&ids.has(e.to));
 // Do not silently change the other group. If incomplete, require reconciliation first.
 validate(other,unchanged);
 const generated=generate(target,random), merged=[...unchanged,...generated.links];
 validate(people,merged);return {links:merged,waiting:[...generated.waiting,...other.filter(p=>!unchanged.some(e=>e.from===p.id)).map(p=>p.id)]};
}

// Preview the exact two-edge adjustment, without mutating the source graph.
export function previewPrayerChange(people,links,from,to){
 validate(people,links);
 const current=links.find(e=>e.from===from), displaced=links.find(e=>e.to===to);
 if(!current||!displaced||current.to===to||from===to||displaced.from===current.to)throw Error('Alteração indisponível');
 const next=links.map(e=>e.from===from?{from,to}:e.from===displaced.from?{from:e.from,to:current.to}:{...e});
 validate(people,next);
 return {links:next,changes:[{from,before:current.to,after:to},{from:displaced.from,before:to,after:current.to}]};
}
