import {test} from 'node:test';import assert from 'node:assert/strict';
import {mkdtemp,writeFile,rm} from 'node:fs/promises';import {tmpdir} from 'node:os';import {join} from 'node:path';
import {validateRemoteAccess,readRemoteAccess} from '../remote-access.mjs';
test('remote config accepts only an exact private Tailscale HTTPS origin',()=>{
 assert.equal(validateRemoteAccess({enabled:false}),null);
 assert.deepEqual(validateRemoteAccess({enabled:true,origin:'https://mac.example.ts.net'}),{enabled:true,origin:'https://mac.example.ts.net'});
 for(const origin of ['http://mac.example.ts.net','https://evil.test','https://mac.example.ts.net.evil.test','https://mac.example.ts.net/path','https://user@mac.example.ts.net','https://mac.example.ts.net?x=1','https://mac.example.ts.net:5780'])assert.throws(()=>validateRemoteAccess({enabled:true,origin}));
});
test('missing config keeps LAN mode; corrupt config fails closed; paths with spaces work',async()=>{
 const dir=await mkdtemp(join(tmpdir(),'Form remote '));try{
 assert.equal(await readRemoteAccess(dir),null);
 await writeFile(join(dir,'remote-access.json'),'{bad');await assert.rejects(readRemoteAccess(dir));
 await writeFile(join(dir,'remote-access.json'),JSON.stringify({enabled:true,origin:'https://form.example.ts.net'}));
 assert.equal((await readRemoteAccess(dir)).origin,'https://form.example.ts.net');
 }finally{await rm(dir,{recursive:true,force:true})}
});
