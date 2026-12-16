import '../public/form/route-model.js';
const R=globalThis.FormRoutes;
const fail=(message,status=400)=>{throw Object.assign(new Error(message),{status})};
export function nearbyInput(input){if(!input||typeof input!=='object'||!Number.isFinite(input.lat)||!Number.isFinite(input.lon)||Math.abs(input.lat)>85||Math.abs(input.lon)>180||![1000,5000,10000].includes(input.distance))fail('Choose a valid location and a 1, 5 or 10 km distance.');return {lat:input.lat,lon:input.lon,distance:input.distance}}
export async function routeLease(db,uid,now=Date.now()){
 const reserve=async(key,until)=>db.prepare('INSERT INTO route_limits (key,until_at) VALUES (?,?) ON CONFLICT(key) DO UPDATE SET until_at=excluded.until_at WHERE route_limits.until_at<?').bind(key,until,now).run();
 const user=await reserve('user:'+uid,now+30000);if(!user.meta.changes)fail('Please wait 30 seconds between route searches.',429);
 const lease=now+90000,r=await reserve('provider',lease);if(!r.meta.changes)fail('The route service is busy. Please try again shortly.',429);
 return async()=>db.prepare('UPDATE route_limits SET until_at=? WHERE key=? AND until_at=?').bind(Date.now()+1200,'provider',lease).run();
}
export async function nearbyRoutes(input,{fetcher=fetch,wait=ms=>new Promise(r=>setTimeout(r,ms))}={}){
 const {lat,lon,distance}=nearbyInput(input),origin=[lon,lat],routes=[];let failed=0;
 for(let i=0;i<3;i++){
  if(i)await wait(1200);
  const endpoint=R.destination(origin,30+i*120,distance*.7);
  const points=[origin,endpoint].map(p=>p.map(v=>v.toFixed(6)).join(',')).join(';');
  const url='https://routing.openstreetmap.de/routed-foot/route/v1/driving/'+points+'?overview=full&geometries=geojson&steps=false&radiuses=150;500';
  try{
   const response=await fetcher(url,{headers:{'User-Agent':'Form-Personal-Running/1.0 (https://form.example.com)','Referer':'https://form.example.com/'},signal:AbortSignal.timeout(12000)});
   if(response.status===429)break;
   if(!response.ok){failed++;continue}
   const data=await response.json();if(data.code!=='Ok'){failed++;continue}
   const source=data.routes?.[0]?.geometry?.coordinates;if(!Array.isArray(source)||source.length>10000){failed++;continue}
   const startOffset=R.meters(origin,source[0]);if(!Number.isFinite(startOffset)||startOffset>150){failed++;continue}
   const coordinates=R.outBack(source,distance);if(coordinates.length>6000)continue;
   if(routes.some(r=>R.similarity(r.coordinates,coordinates)>.72))continue;
   routes.push({id:'nearby-'+crypto.randomUUID(),name:'Nearby run · Option '+(routes.length+1)+' · '+distance/1000+' km',target:distance,coordinates,startOffset:Math.round(startOffset),retrieved:new Date().toISOString(),source:'FOSSGIS OSRM foot / OpenStreetMap',kind:'nearby'});
  }catch{failed++}
 }
 if(!routes.length)fail('No suitable mapped routes were found near this location. Try again later or use a ZIP-code starting point.',503);
 return {routes,message:routes.length<3?'Found '+routes.length+' distinct option'+(routes.length===1?'':'s')+'. Other directions were unavailable or overlapped.':'Three different directions from your nearby mapped starting point.',partial:failed>0};
}
