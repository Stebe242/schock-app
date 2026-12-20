// Baut die Web-App: node build.js [url] [key] → index.html
// src/schock.html ist dieselbe App wie die Offline-Datei; hier kommen nur Server-Adresse, Manifest und Service Worker dazu.
const fs = require('fs');
const url = process.argv[2] || 'https://whvisvecfcaicujadtkn.supabase.co';
const key = process.argv[3] || 'sb_publishable_UVpvczbAeJPcSj2SJ80UuQ_hajQIFJa';
let h = fs.readFileSync(__dirname + '/src/schock.html', 'utf8');
h = h.replace(/\n<link rel="artifact-thumbnail"[^>]*>/, '');
h = h.replace('<title>Schock-Turnier</title>', '<title>Schock-Turnier</title>\n<link rel="manifest" href="manifest.json">');
// iPhone: echtes Icon ohne transparente Ecken statt des eingebetteten, dazu dunkle Startbilder je Gerätegröße
// (sonst ist der Bildschirm beim Start vom Home-Bildschirm einige Sekunden weiß). Bilder liegen in startup/.
h = h.replace(/<link rel="apple-touch-icon" href="data:[^"]*">/, '<link rel="apple-touch-icon" href="apple-touch-icon.png">');
const startup = [[440,956,3],[402,874,3],[420,912,3],[430,932,3],[393,852,3],[428,926,3],[390,844,3],[375,812,3],[414,896,3],[414,896,2],[375,667,2],[414,736,3],[320,568,2]]
  .map(([w, ht, d]) => `<link rel="apple-touch-startup-image" href="startup/startup-${w * d}x${ht * d}.png" media="(device-width: ${w}px) and (device-height: ${ht}px) and (-webkit-device-pixel-ratio: ${d}) and (orientation: portrait)">`);
for (const l of startup) if (!fs.existsSync(__dirname + '/' + l.match(/href="([^"]+)"/)[1])) throw new Error('Startbild fehlt: ' + l);
h = h.replace('<link rel="manifest" href="manifest.json">', '<link rel="manifest" href="manifest.json">\n' + startup.join('\n'));
const cfg = `<script>window.SCHOCK_CLOUD=${JSON.stringify({ url, key })};if('serviceWorker' in navigator&&location.protocol==='https:')addEventListener('load',()=>navigator.serviceWorker.register('sw.js').catch(()=>{}));</script>\n<script>`;
const i = h.indexOf('<script>');
if (i < 0) throw new Error('kein <script> gefunden');
h = h.slice(0, i) + cfg + h.slice(i + 8);
fs.writeFileSync(__dirname + '/index.html', h);
console.log('index.html gebaut (' + Math.round(h.length / 1024) + ' KB) für ' + url);
