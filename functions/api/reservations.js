import { json, fail, readBody, envReady, sb, clean, validPhone, randomCode } from './_lib.js';
export async function onRequestPost({ request, env }) {
  if (!envReady(env)) return fail('O serviço de reservas ainda não está configurado.',503);
  const b=await readBody(request);
  if (!b) return fail('Pedido inválido.');
  const name=clean(b.name,80), phone=clean(b.phone,24), email=clean(b.email,160), date=clean(b.date,10), time=clean(b.time,5), notes=clean(b.notes,1000), guests=Number(b.guests), pref=['round','square','long','any'].includes(b.table_preference)?b.table_preference:'any';
  if(name.length<2 || !validPhone(phone) || !/^\d{4}-\d{2}-\d{2}$/.test(date) || !/^([01]\d|2[0-3]):[0-5]\d$/.test(time) || !Number.isInteger(guests) || guests<1 || guests>30) return fail('Verifique o nome, telefone, data, hora e número de pessoas.');
  const wanted=new Date(`${date}T${time}:00+02:00`);
  if(Number.isNaN(wanted.getTime()) || wanted.getTime()<Date.now()+30*60*1000) return fail('Escolha uma data e hora futuras, com pelo menos 30 minutos de antecedência.');
  try {
    const dup=await sb(env,`reservations?select=id,ref_code,status&phone=eq.${encodeURIComponent(phone)}&reservation_date=eq.${date}&status=in.(pending,confirmed)&limit=10`);
    if(dup?.length) return json({error:'Já existe um pedido activo para este telefone nessa data. Contacte o restaurante se precisar de alterar a reserva.', possible_duplicate:true},409);
    const row={customer_name:name,phone,email:email||null,reservation_at:wanted.toISOString(),reservation_date:date,reservation_time:time,guest_count:guests,status:'pending',notes,table_preference:pref,ref_code:randomCode('MBR')};
    const saved=await sb(env,'reservations?select=ref_code,status,created_at',{method:'POST',headers:{prefer:'return=representation'},body:JSON.stringify(row)});
    return json({ok:true, reservation:saved?.[0]},201);
  } catch(e) { return fail('Não foi possível registar o pedido. Tente novamente ou contacte o restaurante.',500); }
}
