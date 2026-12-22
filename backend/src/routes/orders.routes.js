const router = require('express').Router();
const { pool } = require('../config/database');
const auth = require('../middleware/auth.middleware');
const flow = ['pending','confirmed','preparing','ready','shopping','delivering','delivered'];
const fee = 15000;

function check(ok, status=400, error='Dữ liệu không hợp lệ') {
  if (!ok) throw Object.assign(new Error(error), {http:status});
}
function uuid(v) {
  check(typeof v==='string' && /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(v));
  return v.toLowerCase();
}
function field(v) {
  check(typeof v==='string' && v.trim() && v.length<=2000);
  return v.trim();
}
function day(v) {
  check(typeof v==='string' && /^[1-9]\d{3}-\d\d-\d\d$/.test(v) &&
    Number.isFinite(Date.parse(v)) && new Date(v).toISOString().startsWith(v));
  return v;
}
function handler(roles, action) {
  return async (req,res,next)=>{
    let db;
    try {
      db=await pool.connect();
      await db.query('BEGIN');
      const user=(await db.query("SELECT id,role FROM users WHERE id=$1 AND status='active'",[req.user.id])).rows[0];
      check(user && roles.includes(user.role),403,'Không có quyền');
      const result=await action(db,user,req);
      await db.query('COMMIT');
      res.status(req.method==='POST'?201:200).json(result);
    } catch(e) {
      if(db) await db.query('ROLLBACK').catch(()=>{});
      if(e.http) return res.status(e.http).json({error:e.message});
      next(e);
    } finally { db?.release(); }
  };
}
router.use(auth);

const from=` FROM orders o JOIN markets m ON m.id=o.market_id
 JOIN users c ON c.id=o.customer_id LEFT JOIN users s ON s.id=o.shopper_id `;
const select=`SELECT o.id,o.market_id "marketId",m.name "marketName",c.id "customerId",
 c.full_name "customerName",c.phone "customerPhone",s.id "shopperId",
 s.full_name "shopperName",s.phone "shopperPhone",o.created_at "createdAt",
 o.updated_at "updatedAt",o.assigned_at "assignedAt",o.delivered_at "deliveredAt",
 o.cancelled_at "cancelledAt",o.delivery_slot "deliverySlot",o.delivery_address "deliveryAddress",
 o.delivery_note "deliveryNote",o.subtotal::float8 subtotal,o.delivery_fee::float8 "deliveryFee",
 o.total_amount::float8 "totalAmount",o.payment_method "paymentMethod",
 CASE WHEN o.payment_status='paid' THEN 'paid' ELSE 'unpaid' END "paymentStatus",
 o.status,o.cancellation_reason "cancelReason",
 (SELECT count(*)::int FROM complaints WHERE order_id=o.id) "complaintCount",
 COALESCE((SELECT json_agg(json_build_object('stallId',stall_id,'productId',product_id,
 'productName',product_name,'unit',unit,'quantity',quantity,'unitPrice',unit_price,
 'lineTotal',line_total) ORDER BY id) FROM order_items WHERE order_id=o.id),'[]') items `+from;
async function detail(db,id) {
  return {data:(await db.query(select+' WHERE o.id=$1',[id])).rows[0]};
}
async function read(db,u,{params,query:q}) {
  const args=[], clauses=['TRUE'];
  const bind=v=>'$'+args.push(v);
  if(u.role==='customer') clauses.push('o.customer_id='+bind(u.id));
  if(u.role==='shopper') clauses.push('o.shopper_id='+bind(u.id));
  if(params.id) {
    clauses.push('o.id='+bind(uuid(params.id)));
    const data=(await db.query(select+' WHERE '+clauses.join(' AND '),args)).rows[0];
    check(data,404,'Không tìm thấy đơn');
    return {data};
  }
  const mid=q.market_id??q.marketId, cid=q.customer_id??q.customerId;
  if(mid!=null) clauses.push('o.market_id='+bind(uuid(mid)));
  if(cid!=null) clauses.push('o.customer_id='+bind(uuid(cid)));
  if(q.date!=null){
    const start=bind(day(q.date)+'T00:00:00+07:00')+'::timestamptz';
    clauses.push('o.created_at>='+start+' AND o.created_at<'+start+"+interval '24 hours'");
  }
  if(q.status && q.status!=='all'){
    check([...flow,'completed','cancelled'].includes(q.status));
    clauses.push(['completed','delivered'].includes(q.status) ?
      "o.status IN ('completed','delivered')" : 'o.status='+bind(q.status));
  }
  const term=q.keyword??q.q;
  if(term){
    const key=bind(field(term));
    clauses.push(`(strpos(lower(concat_ws(' ',o.id,m.name,c.full_name,c.phone,s.full_name,s.phone,
      o.delivery_address,o.cancellation_reason)),lower(`+key+`))>0 OR EXISTS
      (SELECT FROM order_items i JOIN stalls st ON st.id=i.stall_id WHERE i.order_id=o.id
      AND strpos(lower(concat_ws(' ',i.product_name,st.name,st.stall_code)),lower(`+key+`))>0))`);
  }
  const page=Number(q.page??1),limit=Number(q.limit??100);
  check(Number.isSafeInteger(page)&&page>0&&Number.isInteger(limit)&&limit>0&&limit<=500);
  const where=' WHERE '+clauses.join(' AND ');
  const total=(await db.query('SELECT count(*)::int total'+from+where,args)).rows[0].total;
  const data=(await db.query(select+where+' ORDER BY o.created_at DESC,o.id LIMIT '+bind(limit)+' OFFSET '+bind((page-1)*limit),args)).rows;
  return {data,pagination:{total,page,limit,totalPages:Math.ceil(total/limit)}};
}
const view=handler(['admin','customer','shopper'],read);
router.get('/',view);
router.get('/:id',view);

async function history(db,id,old,status,user,note=null){
  await db.query(`INSERT INTO order_status_history(order_id,old_status,new_status,changed_by,note)
    VALUES($1,$2,$3,$4,$5)`,[id,old,status,user,note]);
}
router.post('/',handler(['customer'],async(db,u,req)=>{
  const b=req.body||{},mid=uuid(b.marketId);
  check(b.paymentMethod==='cash' && Array.isArray(b.items) && b.items.length && b.items.length<=100);
  check(typeof b.deliverySlot==='string' && /^\d{4}-\d\d-\d\dT(?:[01]\d|2[0-3]):[0-5]\d(?::[0-5]\d(?:\.\d+)?)?(?:Z|[+-]\d\d:\d\d)$/.test(b.deliverySlot)
    && Number.isFinite(Date.parse(b.deliverySlot)),400,'deliverySlot cần giờ ISO 8601 kèm múi giờ');
  day(b.deliverySlot.slice(0,10));
  const cart=new Map();
  for(const item of b.items){
    const id=uuid(item?.productId);
    check(!cart.has(id)&&Number.isInteger(item.quantity)&&item.quantity>0&&item.quantity<=2147483647);
    cart.set(id,item);
  }
  const {rows}=await db.query(`SELECT p.* FROM products p JOIN stalls s ON s.id=p.stall_id
    JOIN markets m ON m.id=s.market_id WHERE m.id=$1 AND m.status='active' AND s.status='approved'
    AND p.status='approved' AND p.is_in_stock AND p.id=ANY($2::uuid[]) ORDER BY p.id FOR UPDATE OF p FOR SHARE OF s,m`,[mid,[...cart.keys()]]);
  check(rows.length===cart.size,409,'Món không còn bán hoặc khác chợ');
  let cents=0;
  for(const p of rows){
    const item=cart.get(p.id);
    if(item.stallId!=null) check(uuid(item.stallId)===p.stall_id);
    check(p.stock_quantity>=item.quantity,409,'Không đủ hàng');
    cents+=Math.round(Number(p.price)*100)*item.quantity;
  }
  check(cents+fee*100<1e12);
  const {id}=(await db.query(`INSERT INTO orders(market_id,customer_id,delivery_address,delivery_slot,delivery_note,
    subtotal,delivery_fee,total_amount,stock_reserved) VALUES($1,$2,$3,$4,$5,$6,$7,$8,true) RETURNING id`,
    [mid,u.id,field(b.deliveryAddress),b.deliverySlot,b.deliveryNote==null||b.deliveryNote===''?null:field(b.deliveryNote),
    cents/100,fee,(cents+fee*100)/100])).rows[0];
  for(const p of rows){
    const qty=cart.get(p.id).quantity;
    await db.query(`INSERT INTO order_items(order_id,market_id,product_id,stall_id,product_name,unit,unit_price,quantity,line_total)
      VALUES($1,$2,$3,$4,$5,$6,$7::numeric,$8::int,$7::numeric*$8::int)`,[id,mid,p.id,p.stall_id,p.name,p.unit,p.price,qty]);
    await db.query('UPDATE products SET stock_quantity=stock_quantity-$2 WHERE id=$1',[p.id,qty]);
  }
  await history(db,id,null,'pending',u.id);
  return detail(db,id);
}));

async function lock(db,u,req){
  const o=(await db.query('SELECT * FROM orders WHERE id=$1 FOR UPDATE',[uuid(req.params.id)])).rows[0];
  check(o && (u.role==='admin'||(u.role==='customer'?o.customer_id:o.shopper_id)===u.id),404,'Không tìm thấy đơn');
  check(!['completed','delivered','cancelled'].includes(o.status),409,'Đơn đã kết thúc');
  return o;
}
router.patch('/:id/assign',handler(['admin'],async(db,u,req)=>{
  const o=await lock(db,u,req),sid=uuid(req.body?.shopperId);
  const r=await db.query(`SELECT id FROM users WHERE role='shopper' AND status='active'
    AND id=$1 AND market_id=$2 FOR SHARE`,[sid,o.market_id]);
  check(r.rows.length,409,'Người đi chợ không hợp lệ hoặc khác chợ');
  await db.query('UPDATE orders SET shopper_id=$2,assigned_by=$3,assigned_at=now(),updated_at=now() WHERE id=$1',[o.id,sid,u.id]);
  return detail(db,o.id);
}));
async function change(db,u,req){
  const o=await lock(db,u,req),b=req.body||{};
  const status=req.path.endsWith('/cancel')?'cancelled':b.status==='completed'?'delivered':b.status;
  let reason=null;
  if(status==='cancelled'){
    check(u.role!=='shopper',403,'Không được hủy');
    reason=field(b.cancelReason??b.reason);
    if(o.stock_reserved) await db.query(`UPDATE products p SET stock_quantity=p.stock_quantity+i.quantity
      FROM order_items i WHERE i.order_id=$1 AND i.product_id=p.id`,[o.id]);
  }else{
    check(u.role!=='customer',403,'Không được đổi trạng thái');
    check(flow.includes(status));
    check(flow[flow.indexOf(o.status)+1]===status,409,'Sai thứ tự trạng thái');
    check(status!=='shopping'||o.shopper_id,409,'Cần gán người đi chợ');
  }
  await db.query(`UPDATE orders SET status=$2::varchar,updated_at=now(),cancellation_reason=$3,
    cancelled_at=CASE WHEN $2='cancelled' THEN now() END,
    delivered_at=CASE WHEN $2='delivered' THEN now() END,
    payment_status=CASE WHEN $2='delivered' THEN 'paid' ELSE payment_status END,
    stock_reserved=stock_reserved AND $2 NOT IN ('cancelled','delivered') WHERE id=$1`,[o.id,status,reason]);
  await history(db,o.id,o.status,status,u.id,reason);
  return detail(db,o.id);
}
router.patch('/:id/status',handler(['admin','customer','shopper'],change));
router.patch('/:id/cancel',handler(['admin','customer'],change));
module.exports=router;
