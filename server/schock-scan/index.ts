// Supabase Edge Function "schock-scan": liest einen fotografierten Spielzettel mit Claude aus.
// Secrets: ANTHROPIC_API_KEY (Pflicht), SCHOCK_MODEL (optional, Standard claude-sonnet-5-5).
// "Verify JWT" AUS lassen – die Funktion prüft den Benutzer selbst über schock_scan_ok (Mitglied des Turniers + Limit).
const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const out = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return out(405, { error: 'method' });
  try {
    const auth = req.headers.get('Authorization') || '';
    const apikey = req.headers.get('apikey') || Deno.env.get('SUPABASE_ANON_KEY') || '';
    const len = Number(req.headers.get('content-length') || 0);
    if (len > 12_000_000) return out(413, { error: 'Bild zu groß' });
    const body = await req.json();
    const turnier = String(body?.turnier || '');
    const prompt = String(body?.prompt || '').slice(0, 20000);
    if (!/^[0-9a-f-]{36}$/i.test(turnier) || !prompt) return out(400, { error: 'format' });

    const ok = await fetch(Deno.env.get('SUPABASE_URL') + '/rest/v1/rpc/schock_scan_ok', {
      method: 'POST',
      headers: { apikey, Authorization: auth, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_id: turnier }),
    });
    if (ok.status === 401 || ok.status === 403) return out(401, { error: 'nicht angemeldet' });
    if (!ok.ok || (await ok.json()) !== true) return out(429, { error: 'Kein Zugriff auf das Turnier oder Scan-Limit (150/Stunde) erreicht' });

    const key = Deno.env.get('ANTHROPIC_API_KEY');
    if (!key) return out(503, { error: 'Scannen ist nicht eingerichtet (ANTHROPIC_API_KEY fehlt)' });
    const types = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
    const content: unknown[] = (Array.isArray(body.images) ? body.images.slice(0, 4) : []).map((i: { media_type?: string; data?: string }) => ({
      type: 'image',
      source: { type: 'base64', media_type: types.includes(i?.media_type || '') ? i.media_type : 'image/jpeg', data: String(i?.data || '') },
    }));
    content.push({ type: 'text', text: prompt });
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'anthropic-version': '2023-06-01', 'x-api-key': key },
      body: JSON.stringify({ model: Deno.env.get('SCHOCK_MODEL') || 'claude-sonnet-5-5', max_tokens: 4096, messages: [{ role: 'user', content }] }),
    });
    const j = await r.json().catch(() => ({}));
    if (r.status === 429 || r.status === 529) return out(429, { error: 'KI gerade überlastet' });
    if (!r.ok) return out(502, { error: j?.error?.message || 'API-Fehler ' + r.status });
    const text = (j.content || []).filter((c: { type: string }) => c.type === 'text').map((c: { text: string }) => c.text).join('');
    return out(200, { text });
  } catch (e) {
    return out(500, { error: String((e as Error)?.message || e) });
  }
});
