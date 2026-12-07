CREATE OR REPLACE FUNCTION public.api_get_category_contributor_leaderboard(p_category_id uuid)
RETURNS TABLE(contributor text, claimed_total bigint)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
  WITH code_rows AS (
    SELECT
      codes.publisher_id,
      NULLIF(BTRIM(codes.contributor), '') AS contributor_name,
      COALESCE(codes.claim_count, 0)::bigint AS claimed_total,
      codes.created_at,
      codes.id,
      CASE
        WHEN codes.publisher_id IS NOT NULL THEN 'publisher:' || codes.publisher_id::text
        ELSE 'legacy:' || LOWER(NULLIF(BTRIM(codes.contributor), ''))
      END AS contributor_key
    FROM public.codes
    WHERE codes.category_id = p_category_id
  ),
  grouped_contributors AS (
    SELECT
      contributor_key,
      SUM(claimed_total) AS claimed_total,
      COALESCE(
        (ARRAY_AGG(contributor_name ORDER BY created_at DESC, id DESC)
          FILTER (WHERE LOWER(contributor_name) NOT IN (
            '匿名訪客',
            'anonymous guest',
            '匿名ゲスト',
            'khách ẩn danh',
            '익명 게스트'
          )))[1],
        (ARRAY_AGG(contributor_name ORDER BY created_at DESC, id DESC))[1]
      ) AS latest_name
    FROM code_rows
    WHERE contributor_key IS NOT NULL
    GROUP BY contributor_key
  )
  SELECT latest_name, claimed_total
  FROM grouped_contributors
  WHERE latest_name IS NOT NULL;
$function$;

REVOKE ALL ON FUNCTION public.api_get_category_contributor_leaderboard(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.api_get_category_contributor_leaderboard(uuid) TO anon, authenticated;
