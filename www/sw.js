const cache='qingqing-1a398a37d98a';
const files=['./','./index.html','./app.webmanifest','./touch.png','./icon-192.png','./icon-512.png','./maskable.png'];
self.addEventListener('install',event=>event.waitUntil(caches.open(cache).then(c=>c.addAll(files))));
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(names=>Promise.all(names.filter(n=>n.startsWith('qingqing-')&&n!==cache).map(n=>caches.delete(n))))));
self.addEventListener('fetch',event=>{
 if(event.request.method!=='GET'||!files.some(p=>new URL(p,self.registration.scope).href===event.request.url))return;
 event.respondWith(caches.open(cache).then(c=>c.match(event.request)).then(r=>r||fetch(event.request)))
});
