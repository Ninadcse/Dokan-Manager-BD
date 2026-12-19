import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

let supabase=null, user=null, shops=[], activeShop=null, role=null, cart=[], lastReceipt=null;
const $=id=>document.getElementById(id), money=n=>'৳'+Number(n||0).toFixed(2);
const show=(id,on)=>$(id).classList.toggle('hidden',!on);
const msg=(id,text)=>$(id).textContent=text;
function safe(s){return String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));}
function config(){return {url:localStorage.getItem('dmb_supabase_url'),key:localStorage.getItem('dmb_supabase_key')};}
async function connect(){
 const url=$('projectUrl').value.trim(), key=$('publicKey').value.trim();
 if(!/^https:\/\/[a-z0-9-]+\.supabase\.co$/i.test(url)||!key){msg('setupStatus','Enter a valid Supabase URL and public key.');return;}
 localStorage.setItem('dmb_supabase_url',url);localStorage.setItem('dmb_supabase_key',key);
 supabase=createClient(url,key,{auth:{persistSession:true,autoRefreshToken:true}});
 msg('setupStatus','Connected to Supabase.');show('setup',false);await boot();
}
async function boot(){
 if(!supabase){const c=config();if(c.url&&c.key){$('projectUrl').value=c.url;$('publicKey').value=c.key;supabase=createClient(c.url,c.key,{auth:{persistSession:true,autoRefreshToken:true}})}}
 if(!supabase){show('setup',true);return;}
 const {data:{session}}=await supabase.auth.getSession();
 if(!session){show('login',true);show('app',false);return;}
 user=session.user;await loadShops();
}
async function signIn(){
 msg('loginStatus','Signing in…');
 const {data,error}=await supabase.auth.signInWithPassword({email:$('email').value.trim(),password:$('password').value});
 if(error){msg('loginStatus',error.message);return;} user=data.user;show('login',false);await loadShops();
}
async function loadShops(){
 const {data,error}=await supabase.from('shop_members').select('shop_id,role,is_active,shops(id,name)').eq('user_id',user.id).eq('is_active',true);
 if(error){show('login',true);msg('loginStatus',error.message);return;}
 shops=(data||[]).map(x=>({id:x.shop_id,name:x.shops?.name||'Shop',role:x.role}));
 if(!shops.length){show('login',true);msg('loginStatus','No shop membership found. Create a shop and owner membership first.');return;}
 $('shopSelect').innerHTML=shops.map(s=>'<option value="'+s.id+'">'+safe(s.name)+'</option>').join('');
 activeShop=shops[0].id;role=shops[0].role;$('shopSelect').value=activeShop;show('login',false);show('app',true);await loadData();
}
async function switchShop(){activeShop=$('shopSelect').value;role=shops.find(s=>s.id===activeShop)?.role;await loadData();}
async function loadData(){
 const s=shops.find(x=>x.id===activeShop);$('shopName').textContent=s?.name||'Shop';$('userRole').textContent='Signed in as '+(role||'member');
 const [{data:products,error:pErr},{data:customers,error:cErr}]=await Promise.all([
 supabase.from('products').select('id,name,barcode,sku,unit,selling_price,stock_qty,is_active').eq('shop_id',activeShop).eq('is_active',true).order('name').limit(500),
 supabase.from('customers').select('id,name,phone').eq('shop_id',activeShop).order('name').limit(500)
 ]);
 if(pErr||cErr){msg('searchStatus',pErr?.message||cErr?.message);return;}
 window.products=products||[];window.customers=customers||[];
 $('customer').innerHTML='<option value="">Walk-in customer</option>'+window.customers.map(c=>'<option value="'+c.id+'">'+safe(c.name)+(c.phone?' · '+safe(c.phone):'')+'</option>').join('');
 renderProducts(window.products);msg('searchStatus','');renderCart();
}
function renderProducts(items){
 $('products').innerHTML=items.length?items.slice(0,60).map(p=>'<button class="product" data-id="'+p.id+'"><strong>'+safe(p.name)+'</strong><div class="muted">'+safe(p.barcode||'No barcode')+' · Stock '+p.stock_qty+'</div><strong>'+money(p.selling_price)+'</strong></button>').join(''):'<p class="muted">No matching products.</p>';
 $('products').querySelectorAll('[data-id]').forEach(b=>b.addEventListener('click',()=>addProduct(b.dataset.id)));
}
function search(){
 const q=$('search').value.trim().toLowerCase();if(!q){renderProducts(window.products||[]);return;}
 const exact=(window.products||[]).find(p=>(p.barcode||'').toLowerCase()===q||(p.sku||'').toLowerCase()===q);
 if(exact){addProduct(exact.id);$('search').value='';renderProducts(window.products);return;}
 const matches=(window.products||[]).filter(p=>p.name.toLowerCase().includes(q)||(p.barcode||'').toLowerCase().includes(q)||(p.sku||'').toLowerCase().includes(q));
 renderProducts(matches);msg('searchStatus',matches.length?matches.length+' matching product(s).':'Product not found. Add its barcode in Inventory first.');
}
function addProduct(id){
 const p=(window.products||[]).find(x=>x.id===id);if(!p)return;
 const line=cart.find(x=>x.id===id);if(line){if(line.qty+1>Number(p.stock_qty)){msg('checkoutStatus','Not enough stock for '+p.name);return;}line.qty++;}
 else {if(Number(p.stock_qty)<=0){msg('checkoutStatus','This product is out of stock.');return;}cart.push({id:p.id,name:p.name,barcode:p.barcode,price:Number(p.selling_price),qty:1,stock:Number(p.stock_qty)});}
 renderCart();
}
function renderCart(){
 $('cart').innerHTML=cart.length?cart.map(x=>'<div class="cartline"><div><strong>'+safe(x.name)+'</strong><div class="muted">'+money(x.price)+' each</div></div><input aria-label="Quantity" type="number" min=".001" step=".001" max="'+x.stock+'" value="'+x.qty+'" data-qty="'+x.id+'"><strong>'+money(x.qty*x.price)+'</strong><button class="btn secondary" data-remove="'+x.id+'" aria-label="Remove">×</button></div>').join(''):'<p class="muted">No products added.</p>';
 $('cart').querySelectorAll('[data-qty]').forEach(i=>i.addEventListener('change',()=>{const x=cart.find(x=>x.id===i.dataset.qty),n=Number(i.value);if(!x)return;if(!Number.isFinite(n)||n<=0||n>x.stock){i.value=x.qty;msg('checkoutStatus','Quantity must be positive and cannot exceed current stock.');return;}x.qty=n;renderCart();}));
 $('cart').querySelectorAll('[data-remove]').forEach(b=>b.addEventListener('click',()=>{cart=cart.filter(x=>x.id!==b.dataset.remove);renderCart();}));
 const sub=cart.reduce((a,x)=>a+x.price*x.qty,0),discount=Math.max(0,Number($('discount').value)||0),total=Math.max(0,sub-discount);
 $('subtotal').textContent=money(sub);$('total').textContent=money(total);$('checkout').disabled=!cart.length||discount>sub;
 if(!$('paid').value)$('paid').placeholder=total.toFixed(2);
}
async function checkout(){
 if(!cart.length)return;
 const subtotal=cart.reduce((a,x)=>a+x.price*x.qty,0),discount=Number($('discount').value)||0,total=Math.max(0,subtotal-discount);
 const paidInput=$('paid').value.trim(),paid=paidInput===''?total:Number(paidInput),customer=$('customer').value,method=$('method').value;
 if(!Number.isFinite(paid)||paid<0||paid>total){msg('checkoutStatus','Amount received must be between zero and the total.');return;}
 if(paid<total&&!customer){msg('checkoutStatus','Select a customer for a due or partial-payment sale.');return;}
 if(method==='credit'&&paid>0){msg('checkoutStatus','Choose cash/mobile/card for a partial payment, or enter zero for credit.');return;}
 $('checkout').disabled=true;msg('checkoutStatus','Processing sale securely…');
 const {data,error}=await supabase.rpc('checkout_sale',{p_shop_id:activeShop,p_items:cart.map(x=>({product_id:x.id,quantity:x.qty})),p_payment_method:method,p_amount_paid:paid,p_customer_id:customer||null,p_discount:discount});
 $('checkout').disabled=false;
 if(error){msg('checkoutStatus',error.message);return;}
 lastReceipt={...data,items:cart.map(x=>({...x})),shop:shops.find(s=>s.id===activeShop)?.name,customer:(window.customers||[]).find(c=>c.id===customer)?.name||'Walk-in customer',method};
 renderReceipt(lastReceipt);cart=[];$('discount').value='0';$('paid').value='';await loadData();msg('checkoutStatus','Sale completed: '+data.invoice_no+'. Print receipt below.');
 $('printReceipt').classList.remove('hidden');
}
function renderReceipt(r){
 $('receipt').innerHTML='<h2>'+safe(r.shop)+'</h2><p>Grocery sales receipt</p><p>'+safe(r.invoice_no)+'</p><p>'+new Date().toLocaleString()+'</p><p>Customer: '+safe(r.customer)+'</p><table>'+r.items.map(x=>'<tr><td>'+safe(x.name)+' × '+x.qty+'</td><td class="right">'+money(x.qty*x.price)+'</td></tr>').join('')+'</table><hr><p>Subtotal: '+money(r.subtotal)+'</p><p>Discount: '+money(r.discount)+'</p><h3>Total: '+money(r.total)+'</h3><p>Paid: '+money(r.paid_amount)+' · Due: '+money(r.due_amount)+'</p><p>Payment: '+safe(r.method)+'</p><p>Thank you!</p>';
}
$('connect').addEventListener('click',connect);$('signIn').addEventListener('click',signIn);$('search').addEventListener('keydown',e=>{if(e.key==='Enter'){e.preventDefault();search();}});$('search').addEventListener('input',()=>{if($('search').value.length>2)search();});
$('discount').addEventListener('input',renderCart);$('paid').addEventListener('input',()=>{});$('checkout').addEventListener('click',checkout);$('shopSelect').addEventListener('change',switchShop);$('refresh').addEventListener('click',loadData);$('signOut').addEventListener('click',async()=>{await supabase.auth.signOut();cart=[];show('app',false);show('login',true);});
const printBtn=document.createElement('button');printBtn.id='printReceipt';printBtn.className='btn hidden no-print';printBtn.style.marginTop='14px';printBtn.textContent='Print last receipt';printBtn.addEventListener('click',()=>window.print());$('app').after(printBtn);
boot().catch(e=>msg('setupStatus',e.message));
