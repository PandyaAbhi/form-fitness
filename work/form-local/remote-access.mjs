import {resolve} from 'node:path';
import {readFile} from 'node:fs/promises';
export function validateRemoteAccess(value){
 if(!value||value.enabled!==true)return null;
 const u=new URL(value.origin);
 if(u.protocol!=='https:'||!u.hostname.endsWith('.ts.net')||u.port||u.username||u.password||u.pathname!=='/'||u.search||u.hash)throw Error('Remote access requires an exact Tailscale HTTPS origin');
 return {enabled:true,origin:u.origin};
}
export async function readRemoteAccess(dataDir){
 try{return validateRemoteAccess(JSON.parse(await readFile(resolve(dataDir,'remote-access.json'),'utf8')))}catch(e){if(e.code==='ENOENT')return null;throw e}
}
