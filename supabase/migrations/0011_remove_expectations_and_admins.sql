-- PS Tracker: Remove obsolete Expectation vs. Reality columns & admin system
-- Safe and idempotent: preserves drop_reason*, actual ratings, reviews, trophies, and all user data.

-- 1. Drop admin-only RPCs and table if created by an earlier draft of migration 0010
DROP POLICY IF EXISTS "Admin update arena settings" ON public.arena_settings;
DROP POLICY IF EXISTS "Admin manage upcoming games" ON public.upcoming_games;
DROP FUNCTION IF EXISTS public.record_verified_metascore(UUID, INTEGER, TEXT, TEXT);
DROP FUNCTION IF EXISTS public.is_app_admin();
DROP TABLE IF EXISTS public.app_admins;

ALTER TABLE IF EXISTS public.upcoming_games
    DROP COLUMN IF EXISTS verified_by;

-- 2. Safely drop obsolete Phase 3 Expectation vs. Reality columns on user_games
-- Phase 4 columns (drop_reason, drop_reason_note, drop_prompt_dismissed_at) are intentionally preserved.
ALTER TABLE IF EXISTS public.user_games
    DROP COLUMN IF EXISTS predicted_rating,
    DROP COLUMN IF EXISTS predicted_rating_locked,
    DROP COLUMN IF EXISTS predicted_at;

NOTIFY pgrst, 'reload schema';
