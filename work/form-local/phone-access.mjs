import {randomBytes,timingSafeEqual} from 'node:crypto';
export function phoneAccess({host,port,protocol='http',publicOrigin,label='Form AI',manifest='/manifest.webmanifest',pin=randomBytes(6).toString('hex'),sessionStore,now=Date.now}){
 const configured=new URL(publicOrigin||protocol+'://'+host+':'+port);
 if(configured.username||configured.password||configured.pathname!=='/'||configured.search||configured.hash||!['http:','https:'].includes(configured.protocol))throw new Error('Invalid Form origin');
 if(publicOrigin&&configured.protocol!=='https:')throw new Error('Remote Form origin requires HTTPS');
 const origin=configured.origin,secure=configured.protocol==='https:',formToken=randomBytes(24).toString('hex'),sessions=new Map(),attempts=new Map();
 const equal=(a,b)=>typeof a==='string'&&Buffer.byteLength(a)===Buffer.byteLength(b)&&timingSafeEqual(Buffer.from(a),Buffer.from(b));
 const send=(res,status,content,type='text/html; charset=utf-8')=>{res.writeHead(status,{'Content-Type':type,'Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(content)};
 const escapeHTML=value=>String(value).replaceAll('&','&amp;').replaceAll('"','&quot;').replaceAll('<','&lt;').replaceAll('>','&gt;');
 const callbackPath=value=>{try{if(typeof value!=='string'||value.length>2048||!value.startsWith('/api/oura/callback?'))return null;const u=new URL(value,origin);return u.origin===origin&&u.pathname==='/api/oura/callback'&&u.searchParams.has('state')?u.pathname+u.search:null}catch{return null}};
 const screen=('<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>Form AI</title><meta name="apple-mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-title" content="Form AI"><link rel="apple-touch-icon" href="/apple-touch-icon-ai.png?v=1"><link rel="icon" href="/favicon-ai.svg?v=1"><link rel="manifest" href="/manifest.webmanifest"></head><body style="margin:0;background:#f7f8f2;color:#204638;font:16px system-ui"><main style="max-width:380px;margin:12vh auto;padding:28px"><img src="/icons/form-ai-wordmark.svg" alt="Form AI" style="width:190px;height:auto"><h1>Form AI on your phone.</h1><p>Private access · Form runs on your Mac.</p><form method="post" action="/phone/pair"><input type="hidden" name="formToken" value="'+formToken+'"><label>Pairing code from your Mac<input name="pin" type="password" autocomplete="one-time-code" required maxlength="64" style="box-sizing:border-box;width:100%;font:inherit;padding:14px;margin:12px 0;border:1px solid #bbc4b7;border-radius:12px"></label><button style="background:#204638;color:white;border:0;border-radius:12px;padding:14px 22px;font:inherit">Open Form</button></form><p style="font-size:13px">Your live Form website remains separate until its entries are imported. '+(secure?'this connection uses HTTPS.':'this local test uses HTTP.')+'</p></main></body></html>').replace('</label><button',sessionStore?'</label><label style="display:block;margin:8px 0 18px"><input type="checkbox" name="remember" value="yes" checked> Remember this browser for 30 days</label><button':'</label><button').replaceAll('Form AI',label).replace('href="/manifest.webmanifest"','href="'+manifest+'"');
 async function guard(req,res){
  res.setHeader('Referrer-Policy','no-referrer');
  if(req.headers.host!==configured.host){send(res,403,'Unrecognized test address.');return false}
  for(const [id,expiry] of sessions)if(expiry<now())sessions.delete(id);
  const cookie=req.headers.cookie?.split(';').map(x=>x.trim()).find(x=>x.startsWith('form_phone='))?.slice(11);
  sessionStore?.prune(now());
  const authorized=cookie&&((sessionStore?.get(cookie)||sessions.get(cookie)||0)>now());
  const asset=req.url.split('?')[0];
  if(['GET','HEAD'].includes(req.method)&&['/manifest.webmanifest','/unified.webmanifest','/apple-touch-icon-ai.png','/favicon-ai.svg','/icons/form-ai.svg','/icons/form-ai-wordmark.svg','/icons/form-ai-192.png','/icons/form-ai-512.png'].includes(asset))return true;
  const requestURL=new URL(req.url,origin);
  if(req.method==='GET'&&requestURL.pathname==='/phone/oura/continue'){
   const target=callbackPath(requestURL.searchParams.get('next'));
   if(!target){send(res,400,'Oura return address is invalid. Start authorization again in Form.');return false}
   if(authorized){res.writeHead(303,{'Location':target,'Cache-Control':'no-store'});res.end();return false}
   send(res,200,screen.replace('<form','<p>Enter your Form code to finish connecting Oura.</p><form').replace('</form>','<input type="hidden" name="returnTo" value="'+escapeHTML(target)+'"></form>'));return false;
  }
  if(!authorized&&req.method==='GET'&&callbackPath(req.url)){
   const next='/phone/oura/continue?'+new URLSearchParams({next:req.url});
   send(res,200,'<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>Finish connecting Oura</title></head><body style="font:18px system-ui;padding:32px;background:#f7f8f2;color:#204638"><h1>Finish connecting Oura</h1><p>Oura returned to Form. Continue securely to your existing Form session.</p><a href="'+escapeHTML(next)+'">Finish connecting Oura</a></body></html>');return false;
  }
  if(req.url==='/phone/pair'&&req.method==='POST'){
   const suppliedOrigin=req.headers.origin;
   if((suppliedOrigin&&suppliedOrigin!=='null'&&suppliedOrigin!==origin)||req.headers['sec-fetch-site']==='cross-site'){send(res,403,'Reload the Form AI pairing page and try again.');return false}
   for(const [ip,a] of attempts)if(a.until<now())attempts.delete(ip);
   const ip=req.socket.remoteAddress||'unknown',a=attempts.get(ip)||{count:0,until:now()+60000};
   if(a.count>=5||attempts.size>100){send(res,429,'Too many pairing attempts. Wait a minute and retry.');return false}
   a.count++;attempts.set(ip,a);let body='';for await(const chunk of req){body+=chunk;if(Buffer.byteLength(body)>1024){send(res,413,'Pairing request too large.');return false}}
   const fields=new URLSearchParams(body);
   if(!equal(fields.get('formToken'),formToken)){send(res,403,screen.replace('<form','<p role="alert">Pairing page expired. Enter the code again.</p><form'));return false}
   if(!equal(new URLSearchParams(body).get('pin'),pin)){send(res,401,screen.replace('<form','<p role="alert">Code did not match. Try again.</p><form'));return false}
   attempts.delete(ip);if(sessions.size>=20)sessions.delete(sessions.keys().next().value);
   const session=randomBytes(32).toString('hex'),lifetime=sessionStore&&fields.get('remember')==='yes'?2592000000:43200000;
   if(sessionStore)sessionStore.set(session,now()+lifetime);else sessions.set(session,now()+lifetime);
   res.writeHead(303,{'Location':callbackPath(fields.get('returnTo'))||'/','Cache-Control':'no-store','Set-Cookie':'form_phone='+session+'; HttpOnly; SameSite=Strict; Path=/; Max-Age='+Math.floor(lifetime/1000)+(secure?'; Secure':'')});res.end();return false;
  }
  if(authorized)return true;
  if(req.url.startsWith('/api/'))send(res,401,JSON.stringify({error:'Pair this iPhone with the Mac first.'}),'application/json');
  else send(res,200,screen);
  return false;
 }
 return {pin,origin,guard};
}
