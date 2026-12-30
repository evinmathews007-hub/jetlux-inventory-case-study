-- Sanitized PostgreSQL / Supabase design patterns used in JetLux Inventory.
-- Demonstrates RLS boundaries, row locking, and atomic multi-table RPCs.
-- No credentials, project URLs, or production data included.

-- 1. Safe Roll Deletion RPC (Admin-only)
-- Allows removing accidental CREATED-only typo entries while keeping real
-- movement history, sales, returns, child splits, and Job Card links protected.
CREATE OR REPLACE FUNCTION public.delete_stock_roll(p_stock_item_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_status text;
  v_job_card_id uuid;
BEGIN
  IF NOT COALESCE(public.is_admin(), false) THEN
    RAISE EXCEPTION 'Only admins can delete stock rolls.'
      USING ERRCODE = '42501';
  END IF;

  IF p_stock_item_id IS NULL THEN
    RAISE EXCEPTION 'Roll ID is required.'
      USING ERRCODE = '22004';
  END IF;

  SELECT status, job_card_id
  INTO v_status, v_job_card_id
  FROM public.stock_items
  WHERE id = p_stock_item_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Stock roll not found or already deleted.'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_job_card_id IS NOT NULL THEN
    RAISE EXCEPTION 'Roll is linked to a Job Card. Use ''Convert to Scrap'' instead.'
      USING ERRCODE = '23503';
  END IF;

  IF v_status IS DISTINCT FROM 'AVAILABLE'
     OR EXISTS (SELECT 1 FROM public.sale_allocations WHERE stock_item_id = p_stock_item_id)
     OR EXISTS (SELECT 1 FROM public.stock_items WHERE parent_stock_item_id = p_stock_item_id)
     OR EXISTS (SELECT 1 FROM public.stock_returns WHERE returned_stock_item_id = p_stock_item_id)
     OR EXISTS (
       SELECT 1 FROM public.stock_movements
       WHERE stock_item_id = p_stock_item_id
         AND movement_type IS DISTINCT FROM 'CREATED'
     ) THEN
    RAISE EXCEPTION 'Roll has linked history and cannot be deleted. Use ''Convert to Scrap'' instead.'
      USING ERRCODE = '23503';
  END IF;

  DELETE FROM public.stock_movements
  WHERE stock_item_id = p_stock_item_id
    AND movement_type = 'CREATED';

  DELETE FROM public.stock_items
  WHERE id = p_stock_item_id;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_stock_roll(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_stock_roll(uuid) TO authenticated;

-- 2. Draft-to-Completed RLS Pattern for Job Cards
-- Everyone in the organization can draft Job Cards, while finalized records
-- are locked to admins and completed strictly through a server-side RPC.
ALTER TABLE public.job_cards ENABLE ROW LEVEL SECURITY;

CREATE POLICY "View job_cards"
ON public.job_cards FOR SELECT TO authenticated
USING (is_admin_or_manager() OR is_staff());

CREATE POLICY "Insert draft job_cards"
ON public.job_cards FOR INSERT TO authenticated
WITH CHECK ((is_admin_or_manager() OR is_staff()) AND status = 'DRAFT');

CREATE POLICY "Update draft or admin job_cards"
ON public.job_cards FOR UPDATE TO authenticated
USING (((is_admin_or_manager() OR is_staff()) AND status = 'DRAFT') OR is_admin())
WITH CHECK (((is_admin_or_manager() OR is_staff()) AND status = 'DRAFT') OR is_admin());

CREATE POLICY "Delete job_cards admin"
ON public.job_cards FOR DELETE TO authenticated
USING (is_admin());

-- 3. Hybrid Cost Snapshot Columns on stock_items
-- Existing rolls default to 'rate_card' / 'estimated'; Job Card completions
-- snapshot 'job_card' / 'actual' plus actual_rate_per_mm and overhead_per_m_used.
ALTER TABLE public.stock_items
  ADD COLUMN IF NOT EXISTS job_card_id uuid REFERENCES public.job_cards(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cost_source text NOT NULL DEFAULT 'rate_card'
    CHECK (cost_source IN ('rate_card', 'job_card', 'manual_override')),
  ADD COLUMN IF NOT EXISTS actual_rate_per_mm numeric(14,6),
  ADD COLUMN IF NOT EXISTS actual_total_cost numeric(14,2),
  ADD COLUMN IF NOT EXISTS overhead_per_m_used numeric(12,2);
