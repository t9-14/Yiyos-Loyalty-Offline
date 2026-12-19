'use strict';
const cacheName='yiyo-loyalty-offline-v1';
const assets=['/offline.html','/offline-ui.js','/offline-ledger.js','/offline-qr.js','/jsQR.js','/loyalty.webmanifest','/loyalty-192.png','/loyalty-512.png'];
self.addEventListener('install',event=>event.waitUntil((async()=>{
  const cache=await caches.open(cacheName);
  const files=await Promise.all(assets.map(async(path)=>{
    const r=await fetch(path,{cache:'reload',credentials:'same-origin',redirect:'error'});
    const type=r.headers.get('content-type')||'';
    if(!r.ok||r.redirected||(path.endsWith('.js')&&!(/javascript|ecmascript/.test(type)))||(path.endsWith('.png')&&!type.startsWith('image/')))throw Error('Offline asset not ready: '+path);
    if(path==='/offline.html'&&!(await r.clone().text()).includes('id="offlineStatus"'))throw Error('Unexpected offline page');
    return [path,r];
  }));
  await Promise.all(files.map(([p,r])=>cache.put(p,r)));await self.skipWaiting();
})()));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
  await Promise.all((await caches.keys()).filter(k=>k.startsWith('yiyo-loyalty-offline-')&&k!==cacheName).map(k=>caches.delete(k)));
  await self.clients.claim();
})()));
self.addEventListener('fetch',event=>{
  const u=new URL(event.request.url);
  if(event.request.method!=='GET'||u.origin!==self.location.origin||!assets.includes(u.pathname))return;
  event.respondWith((async()=>{const c=await caches.open(cacheName);const r=await c.match(u.pathname);return r||fetch(event.request);})());
});
