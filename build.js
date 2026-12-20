// Baut die Web-App: node build.js [url] [key] → index.html
// src/schock.html ist dieselbe App wie die Offline-Datei; hier kommen nur Server-Adresse, Manifest und Service Worker dazu.
const fs = require('fs');
const url = process.argv[2] || 'https://whvisvecfcaicujadtkn.supabase.co';
const key = process.argv[3] || 'sb_publishable_UVpvczbAeJPcSj2SJ80UuQ_hajQIFJa';
let h = fs.readFileSync(__dirname + '/src/schock.html', 'utf8');
h = h.replace(/\n<link rel="artifact-thumbnail"[^>]*>/, '');
h = h.replace('<title>Schock-Turnier</title>', '<title>Schock-Turnier</title>\n<link rel="manifest" href="manifest.json">');
const cfg = `<script>window.SCHOCK_CLOUD=${JSON.stringify({ url, key })};if('serviceWorker' in navigator&&location.protocol==='https:')addEventListener('load',()=>navigator.serviceWorker.register('sw.js').catch(()=>{}));</script>\n<script>`;
const i = h.indexOf('<script>');
if (i < 0) throw new Error('kein <script> gefunden');
h = h.slice(0, i) + cfg + h.slice(i + 8);
fs.writeFileSync(__dirname + '/index.html', h);
console.log('index.html gebaut (' + Math.round(h.length / 1024) + ' KB) für ' + url);
