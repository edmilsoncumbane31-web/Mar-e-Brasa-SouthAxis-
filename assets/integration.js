/* SOUTHAXIS integration bridge: replaces demo-only submit flows with Cloudflare Pages Functions. */
(()=>{
 const $=id=>document.getElementById(id);
 const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
 const showResult=(el,html)=>{if(el)el.innerHTML=html;};
 const validPhone=s=>String(s||'').replace(/\D/g,'').length>=9;
 async function post(path,data){const r=await fetch(path,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(data)});let j={};try{j=await r.json()}catch{}if(!r.ok)throw new Error(j.error||'Não foi possível concluir o pedido.');return j;}
 document.addEventListener('submit',async e=>{
  const form=e.target;
  if(form?.id==='reservationForm'){
   e.preventDefault();e.stopImmediatePropagation();
   const fd=new FormData(form),name=fd.get('name'),phone=fd.get('phone'),email=fd.get('email'),date=fd.get('date'),time=fd.get('time'),guests=fd.get('guests'),notes=fd.get('notes');
   const out=$('reservationResult');showResult(out,'<div class="confirmation"><p>A enviar o pedido de reserva…</p></div>');
   if(!validPhone(phone)){showResult(out,'<div class="confirmation"><p>Confirme o número de telemóvel.</p></div>');return;}
   try{const result=await post('/api/reservations',{name,phone,email,date,time,guests:guests==='7+'?7:Number(guests),notes,table_preference:'any'});showResult(out,`<div class="confirmation"><div class="check">✓</div><h3>Pedido recebido</h3><p>O seu pedido foi registado. A mesa só fica reservada quando o restaurante responder a confirmar.</p><span class="ref-code">${esc(result.reservation.ref_code)}</span><p>Guarde este código para identificar o pedido.</p></div>`);form.reset();if(typeof window.resetReservationPickers==='function')window.resetReservationPickers();}
   catch(err){showResult(out,`<div class="confirmation"><h3>Não foi possível enviar</h3><p>${esc(err.message)}</p></div>`);}
  }
  if(form?.id==='orderForm'){
   e.preventDefault();e.stopImmediatePropagation();
   const fd=new FormData(form),name=fd.get('name'),phone=fd.get('phone'),guests=fd.get('guests'),notes=fd.get('notes');
   let cart={};try{cart=JSON.parse(localStorage.getItem('mb_proto_cart')||'{}')}catch{}
   const items=Object.entries(cart).filter(([,q])=>Number(q)>0).map(([slug,q])=>({slug,quantity:Number(q)}));
   const tableInput=String(fd.get('table')||'').trim();const params=new URLSearchParams(location.search);const table=tableInput||params.get('mesa')||'';
   const drawer=form.closest('.drawer');if(drawer)drawer.insertAdjacentHTML('afterbegin','<div class="menu-note" data-send-status>A enviar encomenda…</div>');
   if(!validPhone(phone)){const n=drawer?.querySelector('[data-send-status]');if(n)n.textContent='Confirme o número de telemóvel.';return;}
   try{const result=await post('/api/orders',{name,phone,guests:guests==='7+'?7:Number(guests||1),notes,table_number:table?Number(table):null,items});if(drawer)drawer.innerHTML=`<div class="confirmation" style="margin-top:40px"><div class="check">✓</div><h3>Encomenda recebida</h3><p>O pedido foi enviado para o restaurante.</p><span class="ref-code">${esc(result.order.ref_code)}</span><p>Total: ${new Intl.NumberFormat('pt-MZ').format(Number(result.order.total))} MT</p><button type="button" class="btn" data-action="done">Concluir</button></div>`;localStorage.removeItem('mb_proto_cart');const fab=$('cartCount');if(fab)fab.textContent='0';drawer?.querySelector('[data-action="done"]')?.addEventListener('click',()=>location.reload());}
   catch(err){const n=drawer?.querySelector('[data-send-status]');if(n)n.textContent=err.message;}
  }
 },true);

 // Sincroniza o cardápio público com o catálogo activo do Supabase via Pages Function.
 async function syncPublicMenu(){try{const response=await fetch('/api/menu',{headers:{accept:'application/json'},cache:'no-store'});if(!response.ok)return;const payload=await response.json();if(!Array.isArray(payload.items))return;window.dispatchEvent(new CustomEvent('mb-menu-updated',{detail:{items:payload.items}}));}catch(err){console.warn('Cardápio remoto indisponível; a versão demonstrativa será mantida.',err);}}
 window.addEventListener('load',syncPublicMenu,{once:true});
 if(location.hash==='#admin'||location.hash==='#dashboard')location.replace('/gestao/');
 window.addEventListener('hashchange',()=>{if(location.hash==='#admin'||location.hash==='#dashboard')location.replace('/gestao/');});
})();
