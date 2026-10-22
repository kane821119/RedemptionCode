CREATE TABLE IF NOT EXISTS public.category_announcements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id uuid NOT NULL REFERENCES public.categories(id) ON DELETE CASCADE,
  content text NOT NULL CHECK (length(btrim(content)) > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS category_announcements_category_created_idx
  ON public.category_announcements (category_id, created_at DESC);

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  RETURN NULLIF(BTRIM(auth.jwt() ->> 'email'), '') IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.admin_users
      WHERE lower(btrim(email)) = lower(btrim(auth.jwt() ->> 'email'))
    );
END;
$function$;

ALTER TABLE public.category_announcements ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON public.category_announcements TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.category_announcements TO authenticated;

DROP POLICY IF EXISTS category_announcements_public_read ON public.category_announcements;
CREATE POLICY category_announcements_public_read
  ON public.category_announcements
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS category_announcements_admin_insert ON public.category_announcements;
CREATE POLICY category_announcements_admin_insert
  ON public.category_announcements
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() IS NOT NULL AND public.is_admin());

DROP POLICY IF EXISTS category_announcements_admin_update ON public.category_announcements;
CREATE POLICY category_announcements_admin_update
  ON public.category_announcements
  FOR UPDATE
  TO authenticated
  USING (auth.uid() IS NOT NULL AND public.is_admin())
  WITH CHECK (auth.uid() IS NOT NULL AND public.is_admin());

DROP POLICY IF EXISTS category_announcements_admin_delete ON public.category_announcements;
CREATE POLICY category_announcements_admin_delete
  ON public.category_announcements
  FOR DELETE
  TO authenticated
  USING (auth.uid() IS NOT NULL AND public.is_admin());
