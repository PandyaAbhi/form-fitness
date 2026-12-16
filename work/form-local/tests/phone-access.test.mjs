import {test} from 'node:test';import assert from 'node:assert/strict';import http from 'node:http';import {phoneAccess} from '../phone-access.mjs';
test('phone pairing protects API, origin, host and expiring sessions',async()=>{let time=Date.now();const access=phoneAccess({host:'127.0.0.1',port:5789,pin:'test-code',now:()=>time});const s=http.createServer(async(req,res)=>{if(await access.guard(req,res)){res.writeHead(200,{'Content-Type':'application/json'});res.end('{"ok":true}')}});await new Promise(r=>s.listen(5789,'127.0.0.1',r));const url=access.origin;try{assert.equal((await fetch(url+'/api/status')).status,401);const html=await(await fetch(url)).text();assert(html.includes('Pairing code'));const token=html.match(/name="formToken" value="([^"]+)"/)[1];const post=(pin='test-code')=>new URLSearchParams({pin,formToken:token}).toString();const badHost=await new Promise((resolve,reject)=>{http.get(url+'/api/status',{headers:{Host:'untrusted.test'}},res=>{res.resume();resolve(res.statusCode)}).on('error',reject)});assert.equal(badHost,403);assert.equal((await fetch(url+'/phone/pair',{method:'POST',body:post(),headers:{Origin:'http://other.test'}})).status,403);assert.equal((await fetch(url+'/phone/pair',{method:'POST',body:post(),headers:{Origin:'null'},redirect:'manual'})).status,303);assert.equal((await fetch(url+'/phone/pair',{method:'POST',body:post(),redirect:'manual'})).status,303);assert.equal((await fetch(url+'/phone/pair',{method:'POST',body:'pin=test-code',headers:{Origin:'null'},redirect:'manual'})).status,403);assert.equal((await fetch(url+'/phone/pair',{method:'POST',body:post(),headers:{Origin:'null','Sec-Fetch-Site':'cross-site'},redirect:'manual'})).status,403);const login=await fetch(url+'/phone/pair',{method:'POST',body:post(),headers:{Origin:url},redirect:'manual'});assert.equal(login.status,303);const cookie=login.headers.get('set-cookie').split(';')[0];assert(login.headers.get('set-cookie').includes('HttpOnly'));assert.equal((await fetch(url+'/api/status',{headers:{Cookie:cookie}})).status,200);time+=43200001;assert.equal((await fetch(url+'/api/status',{headers:{Cookie:cookie}})).status,401);for(let i=0;i<5;i++)assert.equal((await fetch(url+'/phone/pair',{method:'POST',body:post('wrong'),headers:{Origin:url}})).status,401);assert.equal((await fetch(url+'/phone/pair',{method:'POST',body:post('wrong'),headers:{Origin:url}})).status,429)}finally{s.closeAllConnections();await new Promise(r=>s.close(r))}});

test('remote origin is explicit, HTTPS only and independent of bind address',async()=>{
 assert.throws(()=>phoneAccess({host:'127.0.0.1',port:5780,publicOrigin:'http://remote.test'}));
 assert.throws(()=>phoneAccess({host:'127.0.0.1',port:5780,publicOrigin:'https://remote.test/path'}));
 const access=phoneAccess({host:'127.0.0.1',port:5780,publicOrigin:'https://form.example.ts.net'});
 assert.equal(access.origin,'https://form.example.ts.net');
 const run=async(host)=>{let status;const res={setHeader(){},writeHead(s){status=s},end(){}};await access.guard({headers:{host},method:'GET',url:'/api/status',socket:{}},res);return status};
 assert.equal(await run('form.example.ts.net'),401);
 assert.equal(await run('127.0.0.1:5780'),403);
 assert.equal(await run('attacker.test'),403);
});

test('Oura return preserves strict sessions and resumes after explicit same-site continuation',async()=>{
 const access=phoneAccess({host:'127.0.0.1',port:5791,pin:'test-code'});
 const server=http.createServer(async(req,res)=>{if(await access.guard(req,res)){res.writeHead(200);res.end('protected callback reached')}});
 await new Promise(r=>server.listen(5791,'127.0.0.1',r));const base=access.origin;
 try{
  const target='/api/oura/callback?code=example-code&state=example-state';
  const initial=await fetch(base+target);assert.equal(initial.status,200);assert((await initial.text()).includes('Finish connecting Oura'));
  const next='/phone/oura/continue?'+new URLSearchParams({next:target});
  const html=await(await fetch(base+next)).text();assert(html.includes('name="returnTo"'));const token=html.match(/name="formToken" value="([^"]+)"/)[1];
  const login=await fetch(base+'/phone/pair',{method:'POST',headers:{Origin:base},body:new URLSearchParams({pin:'test-code',formToken:token,returnTo:target}),redirect:'manual'});
  assert.equal(login.status,303);assert.equal(login.headers.get('location'),target);assert(login.headers.get('set-cookie').includes('SameSite=Strict'));
  const cookie=login.headers.get('set-cookie').split(';')[0];
  const resume=await fetch(base+next,{headers:{Cookie:cookie},redirect:'manual'});assert.equal(resume.status,303);assert.equal(resume.headers.get('location'),target);
  assert.equal(await(await fetch(base+target,{headers:{Cookie:cookie}})).text(),'protected callback reached');
  assert.equal((await fetch(base+'/phone/oura/continue?next=https://attacker.test')).status,400);
  assert.equal((await fetch(base+'/api/status')).status,401);
  const injected=await fetch(base+'/phone/pair',{method:'POST',headers:{Origin:base},body:new URLSearchParams({pin:'test-code',formToken:token,returnTo:'https://attacker.test'}),redirect:'manual'});assert.equal(injected.headers.get('location'),'/');
 }finally{server.closeAllConnections();await new Promise(r=>server.close(r))}
});

test('remembered browser survives server recreation and expires without accepting forged tokens',async()=>{
 let time=Date.now();const stored=new Map();const sessionStore={get:k=>stored.get(k),set:(k,v)=>stored.set(k,v),prune:t=>{for(const [k,v] of stored)if(v<=t)stored.delete(k)}};
 const options={host:'127.0.0.1',port:5792,pin:'test-code',sessionStore,now:()=>time};let access=phoneAccess(options);
 const server=http.createServer(async(req,res)=>{if(await access.guard(req,res)){res.writeHead(200);res.end('authorized')}});await new Promise(r=>server.listen(5792,'127.0.0.1',r));
 try{const html=await(await fetch(access.origin)).text();assert(html.includes('Remember this browser for 30 days'));const token=html.match(/name="formToken" value="([^"]+)"/)[1];const response=await fetch(access.origin+'/phone/pair',{method:'POST',headers:{Origin:access.origin},body:new URLSearchParams({pin:'test-code',formToken:token,remember:'yes'}),redirect:'manual'});const cookie=response.headers.get('set-cookie').split(';')[0];assert(response.headers.get('set-cookie').includes('Max-Age=2592000'));access=phoneAccess(options);time+=86400000;assert.equal((await fetch(access.origin+'/api/status',{headers:{Cookie:cookie}})).status,200);assert.equal((await fetch(access.origin+'/api/status',{headers:{Cookie:cookie+'tampered'}})).status,401);time+=30*86400000;assert.equal((await fetch(access.origin+'/api/status',{headers:{Cookie:cookie}})).status,401)}finally{server.closeAllConnections();await new Promise(r=>server.close(r))}
});
