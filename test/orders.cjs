const assert=require('node:assert/strict'),express=require('express'),request=require('supertest'),Module=require('node:module');
(async()=>{
 const db=await require('./base.cjs')();
 const rows=async sql=>(await db.query(sql)).rows;
 const groups=await rows("select market_id,(created_at at time zone 'Asia/Ho_Chi_Minh')::date d,count(*) n from orders where delivery_address like 'Điểm giao %' group by 1,2");
 assert.equal(groups.length,27);assert(groups.every(x=>+x.n===5));
 const orig=Module._load;
 Module._load=function(name,...rest){
 if(name==='../config/database')return {pool:{connect:async()=>({query:(...a)=>db.query(...a),release(){}})}};
 if(name==='../middleware/auth.middleware')return (req,res,next)=>{req.user={id:req.get('actor')};next()};
 return orig.call(this,name,...rest)};
 const app=express();app.use(express.json());app.use('/api/orders',require('../backend/src/routes/orders.routes'));
 Module._load=orig;
 app.use((e,req,res,next)=>{console.error(e.message,e.detail,e.position);res.sendStatus(500)});
 const marketId=groups[0].market_id;
 const people=async role=>(await rows("select id from users where market_id='"+marketId+"' and role='"+role+"' order by id")).map(x=>x.id);
 const [a]=await people('admin'),[c,c2]=await people('customer'),[s,s2]=await people('shopper');
 const p=(await rows("select p.* from products p join stalls s on p.stall_id=s.id where s.market_id='"+marketId+"' and p.status='approved' and s.status='approved' and p.stock_quantity>=5"))[0];
 const stock=async()=> (await rows("select stock_quantity n from products where id='"+p.id+"'"))[0].n;
 let count=0;
 async function api(actor,m,path,code=200,body){
 const r=await request(app)[m]('/api/orders'+path).set('actor',actor).send(body);
 assert.equal(r.status,code,path+JSON.stringify(r.body).slice(0,140));count++;return r.body.data}
 const list=await api(a,'get','?market_id='+marketId+'&date=2026-12-22&keyword=Điểm'.replace('Điểm',encodeURIComponent('Điểm')));
 assert.equal(list.length,5);assert(list[0].items[0].productId);
 await api(a,'get','?date=2026-02-30',400);
 const cart={marketId,deliverySlot:'2026-12-29T10:00:00+07:00',deliveryAddress:'42 Lê Lợi',paymentMethod:'cash',items:[{productId:p.id,quantity:2,unitPrice:1}],deliveryFee:0};
 await api(c,'post','',400,{...cart,paymentMethod:'online'});
 await api(c,'post','',409,{...cart,items:[{productId:p.id,quantity:999999}]});
 const o=await api(c,'post','',201,cart);
 assert.equal(o.totalAmount,2*p.price+15000);assert.equal(o.paymentStatus,'unpaid');assert.equal(await stock(),p.stock_quantity-2);
 const path='/'+o.id;
 await api(c2,'get',path,404);await api(c,'get',path);
 await api(c,'patch',path+'/assign',403,{shopperId:s});
 for(const shopperId of [s2,s])await api(a,'patch',path+'/assign',200,{shopperId});
 await api(s2,'get',path,404);
 const update=(actor,status,code)=>api(actor,'patch',path+'/status',code,{status});
 await update(s,'ready',409);await update(c,'confirmed',403);
 for(const status of ['confirmed','preparing','ready','shopping','delivering','delivered']){
 const r=await update(s,status,200);assert.equal(r.status,status);if(status==='delivered')assert(r.deliveredAt&&r.paymentStatus==='paid')}
 await api(c,'patch',path+'/cancel',409,{cancelReason:'Đổi lịch'});
 const b=await api(c,'post','',201,cart);
 await api(c,'patch','/'+b.id+'/cancel',400,{});
 const cancel=await api(c,'patch','/'+b.id+'/status',200,{status:'cancelled',cancelReason:'Bận'});
 assert(cancel.cancelledAt&&cancel.cancelReason==='Bận');assert.equal(await stock(),p.stock_quantity-2);
 await db.query("UPDATE orders SET created_at='2026-12-21 17:00:00+00' WHERE id=$1",[b.id]);
 const filtered=async date=>(await api(a,"get","?marketId="+marketId+"&date="+date)).some(row=>row.id===b.id);
 assert(await filtered("2026-12-22"));assert(!await filtered("2026-12-21"));
 await db.query("UPDATE orders SET created_at='2026-12-22 17:00:00+00' WHERE id=$1",[b.id]);
 assert(!await filtered("2026-12-22"));assert(await filtered("2026-12-23"));
 console.log(count,'HTTP checks passed');await db.close();
})().catch(e=>{console.error(e.message,e.stack.slice(0,350));process.exit(1)})
