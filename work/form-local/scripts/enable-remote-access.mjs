// Run from the installed Form runtime after Tailscale is connected.
import {execFileSync} from 'node:child_process';
import {readFile,writeFile,rename,unlink} from 'node:fs/promises';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {validateRemoteAccess} from '../remote-access.mjs';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const cli='/Applications/Tailscale.app/Contents/MacOS/Tailscale';
const cliEnv={...process.env,TAILSCALE_BE_CLI:'1'};
const status=JSON.parse(execFileSync(cli,['status','--json'],{encoding:'utf8',env:cliEnv,timeout:20000}));
if(status.BackendState!=='Running')throw Error('Connect Tailscale and sign in first.');
const dns=status.Self?.DNSName?.replace(/\.$/,'');
if(!dns)throw Error('Tailscale did not provide this Mac’s DNS name.');
const config=validateRemoteAccess({enabled:true,origin:'https://'+dns});
// Serve is private to the tailnet. Never enable Funnel/public access.
// HTTPS terminates at Serve; the self-signed backend is bound to loopback only.
execFileSync(cli,['serve','--bg','https+insecure://127.0.0.1:5780'],{stdio:'inherit',env:cliEnv,timeout:45000});
const file=resolve(root,'data/unified/remote-access.json');
let previous;try{previous=await readFile(file)}catch(e){if(e.code!=='ENOENT')throw e}
await writeFile(file+'.tmp',JSON.stringify(config),{mode:0o600});await rename(file+'.tmp',file);
try{
 for(const service of ['server','setup'])execFileSync('launchctl',['kickstart','-k',`gui/${process.getuid()}/com.form.mac.${service}`]);
}catch(e){
 if(previous)await writeFile(file,previous,{mode:0o600});else await unlink(file);
 for(const service of ['server','setup'])try{execFileSync('launchctl',['kickstart','-k',`gui/${process.getuid()}/com.form.mac.${service}`])}catch{}
 throw e;
}
console.log('Form private address: '+config.origin);
console.log('Connect the iPhone to the same Tailscale account, then open this address in Safari.');
