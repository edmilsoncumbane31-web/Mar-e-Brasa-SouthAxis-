import { json, fail, readBody, envReady, sb, clean, validPhone, randomCode } from './_lib.js';
export async function onRequestPost({ request, env }) {
  if (!envReady(env)) return fail('O serviço de encomendas ainda não está configurado.',503);
  const b=await readBody(request);
  if (!b) return fail('Pedido inválido.');
  const name=clean(b.name,80), phone=clean(b.phone,24), notes=clean(b.notes,1000), guests=Number(b.guests||1), tableNumber=b.table_number?Number(b.table_number):null;
  if(name.length<2 || !validPhone(phone) || !Number.isInteger(guests) || guests<1 || guests>30 || !Array.isArray(b.items) || b.items.length<1 || b.items.length>30) return fail('Verifique os seus dados e os artigos do pedido.');
  try {
    let table=null;
    if(tableNumber!==null){ if(!Number.isInteger(tableNumber)||tableNumber<1||tableNumber>100) return fail('Mesa inválida.'); const t=await sb(env,`dining_tables?select=id,table_number,is_active&table_number=eq.${tableNumber}&is_active=eq.true&limit=1`); if(!t?.length) return fail('A mesa indicada não está disponível.'); table=t[0]; }
    const qty=new Map();
    for(const item of b.items){ const slug=clean(item.slug,80), q=Number(item.quantity); if(!/^[a-zA-Z0-9_-]+$/.test(slug)||!Number.isInteger(q)||q<1||q>20) return fail('Existe um artigo ou quantidade inválida.'); qty.set(slug,(qty.get(slug)||0)+q); }
    const slugs=[...qty.keys()];
    const products=await sb(env,`menu_items?select=id,slug,name,price,is_active&slug=in.(${slugs.join(',')})&is_active=eq.true`);
    if(products.length!==slugs.length) return fail('Um ou mais artigos já não estão disponíveis. Actualize o cardápio.',409);
    const bySlug=new Map(products.map(p=>[p.slug,p]));
    const lines=slugs.map(slug=>({product:bySlug.get(slug),quantity:qty.get(slug)}));
    const total=lines.reduce((sum,l)=>sum+Number(l.product.price)*l.quantity,0);
    const order=await sb(env,'orders?select=id,ref_code,status,total,created_at',{method:'POST',headers:{prefer:'return=representation'},body:JSON.stringify({customer_name:name,phone,status:'new',total,currency:'MZN',notes,guest_count:guests,table_id:table?.id||null,ref_code:randomCode('MBO')})});
    const saved=order?.[0];
    if(!saved?.id) throw new Error('Não foi possível criar o pedido.');
    try {
      await sb(env,'order_items',{method:'POST',body:JSON.stringify(lines.map(l=>({order_id:saved.id,menu_item_id:l.product.id,item_name:l.product.name,quantity:l.quantity,unit_price:l.product.price})))});
    } catch(e) { await sb(env,`orders?id=eq.${saved.id}`,{method:'DELETE'}); throw e; }
    return json({ok:true,order:{ref_code:saved.ref_code,status:saved.status,total:saved.total}},201);
  } catch(e) { return fail('Não foi possível enviar a encomenda. Tente novamente.',500); }
}
