import { json, fail, envReady, sb } from './_lib.js';
export async function onRequestGet({ env }) {
 if(!envReady(env)) return fail('Cardápio ainda não configurado.',503);
 try { const items=await sb(env,'menu_items?select=slug,name,description,category,price,image_url,is_featured&is_active=eq.true&order=display_order.asc'); return json({items}); }
 catch { return fail('Não foi possível carregar o cardápio.',500); }
}
