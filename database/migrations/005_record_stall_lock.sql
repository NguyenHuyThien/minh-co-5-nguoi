-- Existing public schema only. Keep the AFTER UPDATE trigger and its dependencies.
BEGIN;
SET LOCAL lock_timeout = '5s';
DO $check$
BEGIN
  IF NOT EXISTS (
    SELECT FROM pg_catalog.pg_trigger t
    WHERE t.tgrelid = 'public.stalls'::regclass
      AND t.tgname = 'trg_record_lock'
      AND t.tgfoid = 'public.record_stall_lock()'::regprocedure
      AND t.tgenabled IN ('O','A') AND NOT t.tgisinternal
  ) THEN
    RAISE EXCEPTION 'Check trg_record_lock on public.stalls before applying 005';
  END IF;
  PERFORM v.merchant_id, v.market_id, v.stall_id, v.reason
  FROM public.merchant_violations v LIMIT 0;
END $check$;

CREATE OR REPLACE FUNCTION public.record_stall_lock()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.status = 'approved' AND NEW.status = 'locked' AND NEW.owner_id IS NOT NULL THEN
    INSERT INTO public.merchant_violations (merchant_id, market_id, stall_id, reason)
    VALUES (
      NEW.owner_id, NEW.market_id, NEW.id,
      COALESCE(
        NULLIF(regexp_replace(NEW.rejection_reason, '^[[:space:]]+|[[:space:]]+$', '', 'g'), ''),
        'Admin khóa sạp (không có lý do cụ thể).'
      )
    );
  END IF;
  RETURN NEW;
END $$;
COMMIT;
