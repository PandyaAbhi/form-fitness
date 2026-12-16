import {mkdir,writeFile} from 'node:fs/promises';
let input='';for await(const chunk of process.stdin){input+=chunk;if(input.includes('\n'))break}
const {token}=JSON.parse(input),base='https://form.example.com';
await mkdir('data/consolidation-import',{recursive:true,mode:0o700});
for(const [path,name] of [['entries','entries'],['oura/data','oura'],['bridge/data','health']]){
 const r=await fetch(base+'/api/'+path,{headers:{'OAI-Sites-Authorization':'Bearer '+token},redirect:'error',signal:AbortSignal.timeout(30000)});
 if(r.ok){const d=await r.json();await writeFile('data/consolidation-import/'+name+'.json',JSON.stringify(d),{mode:0o600});console.log(name+': saved complete response');}else console.log(name+': HTTP '+r.status);
}
