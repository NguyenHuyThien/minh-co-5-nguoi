const {PGlite}=require('@electric-sql/pglite'),fs=require('fs');
module.exports=async()=>{
 const db=new PGlite();
 for(const f of ['database/schema.sql','database/seed.sql','database/migrations/003_orders.sql','database/migrations/003_orders.sql','database/seed_orders_demo.sql','database/seed_orders_demo.sql']){
 try{await db.exec(fs.readFileSync(f,'utf8').replace('CREATE EXTENSION IF NOT EXISTS pgcrypto;',''))}
 catch(e){console.log(f,e.message,e.detail,e.position,e.where);throw Error('sql')}
 }
 console.log((await db.query('select count(*) from orders')).rows);return db
}
if(require.main===module)module.exports().catch(()=>process.exit(1))
