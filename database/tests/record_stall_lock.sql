-- Local PostgreSQL only. Fixtures and generated history are rolled back.
BEGIN;
SET LOCAL search_path = public, pg_catalog;
DO $test$
DECLARE
  m uuid := gen_random_uuid();
  a uuid := gen_random_uuid();
  u uuid := gen_random_uuid();
  s uuid := gen_random_uuid();
  supplied text;
  expected text;
  total integer := 0;
  entry uuid;
  seen_ids uuid[] := ARRAY[]::uuid[];
  fallback constant text := 'Admin khóa sạp (không có lý do cụ thể).';
BEGIN
  INSERT INTO markets(id,name,address) VALUES(m,'Test market','Local');
  INSERT INTO market_areas(id,market_id,name) VALUES(a,m,'Test area');
  INSERT INTO users(id,full_name,email,password_hash,role)
    VALUES(u,'Test merchant',u::text||'@example.invalid','TEST_ONLY','merchant');
  INSERT INTO stalls(id,market_id,area_id,stall_code,name,owner_id,status)
    VALUES(s,m,a,'LOCK-01','Test stall',u,'approved');

  IF EXISTS (SELECT FROM merchant_violations WHERE stall_id=s) THEN
    RAISE EXCEPTION 'Unexpected history on insert';
  END IF;

  FOREACH supplied IN ARRAY ARRAY[NULL::text,'','   ',E'\t\n ','  Thiếu giấy phép  '] LOOP
    expected := CASE WHEN supplied LIKE '%Thiếu%' THEN 'Thiếu giấy phép' ELSE fallback END;
    UPDATE stalls SET rejection_reason=supplied WHERE id=s;
    -- Match updateStatusIfCurrent: no reason parameter in the status change.
    UPDATE stalls SET status='locked', updated_at=now()
      WHERE id=s AND status='approved';
    IF NOT FOUND THEN RAISE EXCEPTION 'Lock failed'; END IF;
    total := total+1;
    IF (SELECT count(*) FROM merchant_violations WHERE stall_id=s)<>total THEN
      RAISE EXCEPTION 'Lock % did not write exactly one row',total;
    END IF;
    SELECT id INTO entry FROM merchant_violations
      WHERE stall_id=s AND market_id=m AND merchant_id=u AND reason=expected
        AND NOT (id = ANY(seen_ids));
    IF NOT FOUND THEN RAISE EXCEPTION 'Incorrect reason or owner on lock %',total; END IF;
    seen_ids := array_append(seen_ids,entry);
    UPDATE stalls SET status='locked' WHERE id=s;
    UPDATE stalls SET status='approved',updated_at=now() WHERE id=s AND status='locked';
    IF NOT FOUND OR NOT EXISTS (SELECT FROM stalls WHERE id=s AND status='approved' AND owner_id=u)
       OR (SELECT count(*) FROM merchant_violations WHERE stall_id=s)<>total
       OR NOT EXISTS (SELECT FROM merchant_violations WHERE id=entry AND reason=expected) THEN
      RAISE EXCEPTION 'Repeated status or unlock changed history at cycle %',total;
    END IF;
  END LOOP;
  RAISE NOTICE 'PASS: % locks, 5 repeated updates, 5 unlocks, 5 history rows',total;
END $test$;
ROLLBACK;
