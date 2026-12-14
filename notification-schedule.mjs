// Pure scheduling policy; no network, credentials or push delivery.
export function planEventReminders({startsAt, morning=true, fiveHours=false, twoHours=true}) {
  const start=new Date(startsAt);
  if(!Number.isFinite(start.getTime()) || typeof startsAt!=="string" || !/(Z|[+-]\d{2}:\d{2})$/.test(startsAt)) throw new Error("Data com fuso obrigatório");
  const fmt=new Intl.DateTimeFormat("en-CA",{timeZone:"America/Sao_Paulo",year:"numeric",month:"2-digit",day:"2-digit"});
  const parts=d=>Object.fromEntries(fmt.formatToParts(d).map(p=>[p.type,p.value]));
  const day=d=>{const p=parts(d);return p.year+"-"+p.month+"-"+p.day};
  const date=day(start);
  // Current Brasília offset is UTC-03. Resolve wall time via Intl to avoid hardcoding future DST.
  const wall=new Intl.DateTimeFormat("en-GB",{timeZone:"America/Sao_Paulo",hour:"2-digit",minute:"2-digit",hourCycle:"h23"});
  let am=new Date(date+"T09:00:00Z");
  for(let i=0;i<3;i++){const [h,m]=wall.format(am).split(":").map(Number);am=new Date(+am+(540-h*60-m)*60000);}
  const slots=[];
  if(morning && am<start)slots.push({kind:"morning",at:am.toISOString()});
  for(const [enabled,hours,kind] of [[fiveHours,5,"five_hours"],[twoHours,2,"two_hours"]]){
    if(!enabled)continue;
    const at=new Date(+start-hours*3600000);
    if(day(at)!==date || Number(wall.format(at).split(":")[0])<7)continue;
    if(slots.some(s=>Math.abs(Date.parse(s.at)-+at)<3600000))continue;
    slots.push({kind,at:at.toISOString()});
  }
  return slots.sort((a,b)=>a.at.localeCompare(b.at));
}
