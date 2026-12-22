// Panel service worker: makes the panel installable as an app. It caches nothing (orders and stock must always be
// fresh); when the internet is off, a page opened from the app shows a short "no internet" note instead of a browser error.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  if (e.request.mode !== 'navigate') return;
  e.respondWith(fetch(e.request).catch(() => new Response(
    '<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1"><title>No internet</title>' +
    '<body style="font-family:system-ui,sans-serif;background:#1B1712;color:#F1E3C8;display:grid;place-items:center;min-height:100vh;margin:0;text-align:center;padding:24px">' +
    '<div><h1 style="font-size:22px">No internet</h1><p>Check the connection, then try again.</p>' +
    '<button onclick="location.reload()" style="margin-top:12px;padding:12px 20px;border:0;border-radius:10px;background:#C2410C;color:#fff;font-size:16px">Try again</button></div>',
    { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8' } })));
});
