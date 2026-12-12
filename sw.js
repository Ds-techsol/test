const V='komam-v13',CDN='https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js';
const SHELL=['./','index.html','manifest.json','icon-192.png','icon-512.png','icon-maskable-512.png','logo.png'];
self.addEventListener('install',e=>{e.waitUntil((async()=>{const c=await caches.open(V);await c.addAll(SHELL);try{await c.put(CDN,await fetch(CDN,{mode:'no-cors'}))}catch(x){}self.skipWaiting()})())});
self.addEventListener('activate',e=>{e.waitUntil((async()=>{for(const k of await caches.keys())if(k!==V)await caches.delete(k);await clients.claim()})())});
// Pages (index.html) : réseau d'abord (4 s max) pour que les mises à jour arrivent dès la 1re ouverture, cache en secours hors ligne.
// Autres fichiers : cache d'abord, rafraîchi en arrière-plan.
self.addEventListener('fetch',e=>{const r=e.request,u=new URL(r.url);
if(r.method!=='GET'||u.hostname.endsWith('supabase.co'))return;
e.respondWith((async()=>{const c=await caches.open(V);
if(r.mode==='navigate'){
  try{const x=await Promise.race([fetch(r),new Promise((_,j)=>setTimeout(()=>j(0),4000))]);if(x&&x.ok)c.put('index.html',x.clone());return x}
  catch(err){return (await c.match('index.html'))||(await c.match('./'))||Response.error()}
}
const hit=await c.match(r,{ignoreSearch:true});
const net=fetch(r).then(x=>{if(x&&(x.ok||x.type==='opaque'))c.put(r,x.clone());return x}).catch(()=>null);
e.waitUntil(net);
return hit||(await net)||Response.error()})())});

self.addEventListener('notificationclick',e=>{e.notification.close();e.waitUntil(clients.matchAll({type:'window',includeUncontrolled:true}).then(l=>l.length?l[0].focus():clients.openWindow('./')))});
