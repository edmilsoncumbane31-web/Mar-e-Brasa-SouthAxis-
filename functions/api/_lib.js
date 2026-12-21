const headers = { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' };
export function json(data, status=200) { return new Response(JSON.stringify(data), { status, headers }); }
export function fail(message, status=400) { return json({ error: message }, status); }
export async function readBody(request) {
  try { return await request.json(); } catch { return null; }
}
export function envReady(env) { return !!(env.SUPABASE_URL && env.SUPABASE_SERVICE_ROLE_KEY); }
export async function sb(env, path, options={}) {
  const response = await fetch(`${env.SUPABASE_URL}/rest/v1/${path}`, {
    ...options,
    headers: {
      apikey: env.SUPABASE_SERVICE_ROLE_KEY,
      authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
      'content-type': 'application/json',
      ...(options.headers || {})
    }
  });
  const text = await response.text();
  let data=null; try { data=text ? JSON.parse(text) : null; } catch {}
  if (!response.ok) throw new Error(data?.message || data?.hint || `Supabase respondeu ${response.status}`);
  return data;
}
export function clean(value, max=200) { return String(value ?? '').trim().slice(0,max); }
export function validPhone(value) { return /^[+\d\s().-]{9,22}$/.test(String(value||'')) && String(value).replace(/\D/g,'').length >= 9; }
export function randomCode(prefix) {
  const bytes = new Uint8Array(8); crypto.getRandomValues(bytes);
  return prefix + '-' + [...bytes].map(x=>x.toString(16).padStart(2,'0')).join('').toUpperCase();
}
