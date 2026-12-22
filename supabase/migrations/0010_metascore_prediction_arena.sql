-- PS Tracker: Simplified Upcoming Games & Metascore Prediction System
-- Predicts professional critics' Metacritic Metascore (0-100) for upcoming PlayStation games.
-- No admin system: upcoming game metadata and verified critic scores are updated server-side
-- via Supabase Edge Functions using service_role.

-- 1. Configurable Arena settings (e.g., leaderboard minimum completed predictions)
CREATE TABLE IF NOT EXISTS public.arena_settings (
    id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    leaderboard_min_completed INTEGER NOT NULL DEFAULT 3 CHECK (leaderboard_min_completed >= 1),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO public.arena_settings (id, leaderboard_min_completed)
VALUES (1, 3)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.arena_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin update arena settings" ON public.arena_settings;
DROP POLICY IF EXISTS "Public read arena settings" ON public.arena_settings;
CREATE POLICY "Public read arena settings" ON public.arena_settings
    FOR SELECT TO anon, authenticated
    USING (true);

-- 2. Upcoming PlayStation Games catalog (synced server-side from RAWG via Edge Functions)
CREATE TABLE IF NOT EXISTS public.upcoming_games (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    external_source TEXT NOT NULL DEFAULT 'rawg' CHECK (external_source IN ('rawg', 'igdb')),
    external_id TEXT NOT NULL,
    title TEXT NOT NULL CHECK (char_length(title) >= 1),
    cover_url TEXT,
    backdrop_url TEXT,
    release_date DATE,
    release_window TEXT,
    is_tba BOOLEAN NOT NULL DEFAULT false,
    platforms TEXT[] NOT NULL DEFAULT ARRAY['PS5']::TEXT[],
    developer TEXT,
    publisher TEXT,
    summary TEXT,
    official_url TEXT,
    prediction_status TEXT NOT NULL DEFAULT 'open'
        CHECK (prediction_status IN ('open', 'metascore_available', 'closed')),
    actual_metascore INTEGER CHECK (actual_metascore IS NULL OR (actual_metascore >= 0 AND actual_metascore <= 100)),
    score_source TEXT,
    score_source_url TEXT,
    score_verified_at TIMESTAMPTZ,
    synced_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_upcoming_games_source_ext UNIQUE (external_source, external_id)
);

CREATE INDEX IF NOT EXISTS idx_upcoming_games_status ON public.upcoming_games (prediction_status);
CREATE INDEX IF NOT EXISTS idx_upcoming_games_release ON public.upcoming_games (release_date NULLS LAST);

ALTER TABLE public.upcoming_games ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admin manage upcoming games" ON public.upcoming_games;
DROP POLICY IF EXISTS "Public read upcoming games" ON public.upcoming_games;
CREATE POLICY "Public read upcoming games" ON public.upcoming_games
    FOR SELECT TO anon, authenticated
    USING (true);

-- 3. Community Metascore Predictions (one active prediction per user per game, 0-100)
CREATE TABLE IF NOT EXISTS public.metascore_predictions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    upcoming_game_id UUID NOT NULL REFERENCES public.upcoming_games(id) ON DELETE CASCADE,
    predicted_score INTEGER NOT NULL CHECK (predicted_score >= 0 AND predicted_score <= 100),
    is_locked BOOLEAN NOT NULL DEFAULT false,
    locked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_metascore_prediction_user_game UNIQUE (user_id, upcoming_game_id)
);

CREATE INDEX IF NOT EXISTS idx_metascore_predictions_game ON public.metascore_predictions (upcoming_game_id);
CREATE INDEX IF NOT EXISTS idx_metascore_predictions_user ON public.metascore_predictions (user_id);

ALTER TABLE public.metascore_predictions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users read own predictions" ON public.metascore_predictions;
CREATE POLICY "Users read own predictions" ON public.metascore_predictions
    FOR SELECT TO authenticated
    USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users insert own prediction while open" ON public.metascore_predictions;
CREATE POLICY "Users insert own prediction while open" ON public.metascore_predictions
    FOR INSERT TO authenticated
    WITH CHECK (
        auth.uid() = user_id
        AND is_locked = false
        AND EXISTS (
            SELECT 1 FROM public.upcoming_games ug
            WHERE ug.id = upcoming_game_id
              AND ug.prediction_status = 'open'
              AND ug.actual_metascore IS NULL
        )
    );

DROP POLICY IF EXISTS "Users update own prediction while open" ON public.metascore_predictions;
CREATE POLICY "Users update own prediction while open" ON public.metascore_predictions
    FOR UPDATE TO authenticated
    USING (
        auth.uid() = user_id
        AND is_locked = false
        AND EXISTS (
            SELECT 1 FROM public.upcoming_games ug
            WHERE ug.id = upcoming_game_id
              AND ug.prediction_status = 'open'
              AND ug.actual_metascore IS NULL
        )
    )
    WITH CHECK (
        auth.uid() = user_id
        AND is_locked = false
        AND EXISTS (
            SELECT 1 FROM public.upcoming_games ug
            WHERE ug.id = upcoming_game_id
              AND ug.prediction_status = 'open'
              AND ug.actual_metascore IS NULL
        )
    );

DROP POLICY IF EXISTS "Users delete own prediction while open" ON public.metascore_predictions;
CREATE POLICY "Users delete own prediction while open" ON public.metascore_predictions
    FOR DELETE TO authenticated
    USING (
        auth.uid() = user_id
        AND is_locked = false
        AND EXISTS (
            SELECT 1 FROM public.upcoming_games ug
            WHERE ug.id = upcoming_game_id
              AND ug.prediction_status = 'open'
              AND ug.actual_metascore IS NULL
        )
    );

-- 4. Automatic lock trigger when a verified Metascore is recorded
-- Note: Passing release_date does NOT close predictions; only actual_metascore does.
CREATE OR REPLACE FUNCTION public.handle_verified_metascore_lock()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NEW.actual_metascore IS NOT NULL AND OLD.actual_metascore IS NULL THEN
        NEW.prediction_status := 'metascore_available';
        NEW.score_verified_at := COALESCE(NEW.score_verified_at, now());
        NEW.updated_at := now();
        UPDATE public.metascore_predictions
        SET is_locked = true,
            locked_at = COALESCE(locked_at, now()),
            updated_at = now()
        WHERE upcoming_game_id = NEW.id AND is_locked = false;
    ELSIF NEW.prediction_status = 'closed' AND OLD.prediction_status <> 'closed' THEN
        NEW.updated_at := now();
        UPDATE public.metascore_predictions
        SET is_locked = true,
            locked_at = COALESCE(locked_at, now()),
            updated_at = now()
        WHERE upcoming_game_id = NEW.id AND is_locked = false;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_upcoming_games_lock_predictions ON public.upcoming_games;
CREATE TRIGGER trg_upcoming_games_lock_predictions
    BEFORE UPDATE ON public.upcoming_games
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_verified_metascore_lock();

-- 5. Anonymous aggregate stats RPC with histogram distribution buckets
CREATE OR REPLACE FUNCTION public.get_upcoming_game_stats(target_game_id UUID)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT jsonb_build_object(
        'count', COUNT(*)::int,
        'average', ROUND(AVG(predicted_score)::numeric, 1),
        'median', ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY predicted_score)::numeric, 1),
        'min_score', MIN(predicted_score),
        'max_score', MAX(predicted_score),
        'distribution', jsonb_build_object(
            '0-49', COUNT(*) FILTER (WHERE predicted_score < 50)::int,
            '50-59', COUNT(*) FILTER (WHERE predicted_score >= 50 AND predicted_score < 60)::int,
            '60-69', COUNT(*) FILTER (WHERE predicted_score >= 60 AND predicted_score < 70)::int,
            '70-79', COUNT(*) FILTER (WHERE predicted_score >= 70 AND predicted_score < 80)::int,
            '80-89', COUNT(*) FILTER (WHERE predicted_score >= 80 AND predicted_score < 90)::int,
            '90-100', COUNT(*) FILTER (WHERE predicted_score >= 90)::int
        )
    )
    FROM public.metascore_predictions
    WHERE upcoming_game_id = target_game_id;
$$;

-- 6. Batch summary RPC so the Upcoming Games grid renders community averages without N+1 queries
CREATE OR REPLACE FUNCTION public.get_upcoming_games_community_summary()
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT COALESCE(
        jsonb_object_agg(
            upcoming_game_id::text,
            jsonb_build_object(
                'count', cnt,
                'average', avg_score
            )
        ),
        '{}'::jsonb
    )
    FROM (
        SELECT
            upcoming_game_id,
            COUNT(*)::int AS cnt,
            ROUND(AVG(predicted_score)::numeric, 1) AS avg_score
        FROM public.metascore_predictions
        GROUP BY upcoming_game_id
    ) s;
$$;

-- 7. Per-game closest predictions RPC (only returns rows once actual_metascore is verified)
CREATE OR REPLACE FUNCTION public.get_game_prediction_results(target_game_id UUID)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT COALESCE(
        jsonb_agg(
            jsonb_build_object(
                'user_id', p.user_id,
                'display_name', COALESCE(pr.psn_online_id, pr.display_name, 'Player'),
                'avatar_url', pr.avatar_url,
                'predicted_score', p.predicted_score,
                'actual_metascore', ug.actual_metascore,
                'error', ABS(p.predicted_score - ug.actual_metascore)
            )
            ORDER BY ABS(p.predicted_score - ug.actual_metascore) ASC, p.created_at ASC
        ),
        '[]'::jsonb
    )
    FROM public.metascore_predictions p
    INNER JOIN public.upcoming_games ug ON ug.id = p.upcoming_game_id
    LEFT JOIN public.profiles pr ON pr.id = p.user_id
    LEFT JOIN public.privacy_settings ps ON ps.user_id = p.user_id
    WHERE p.upcoming_game_id = target_game_id
      AND ug.actual_metascore IS NOT NULL
      AND COALESCE(ps.is_profile_public, true) = true;
$$;

-- 8. Accuracy Leaderboard RPC (ranks by lowest MAE; enforces configurable min threshold)
CREATE OR REPLACE FUNCTION public.get_prediction_leaderboard(period_days INTEGER DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    min_required INTEGER;
    result JSONB;
BEGIN
    SELECT COALESCE(leaderboard_min_completed, 3)
    INTO min_required
    FROM public.arena_settings
    WHERE id = 1;

    SELECT COALESCE(
        jsonb_agg(
            row_obj
            ORDER BY (row_obj->>'qualified')::boolean DESC,
                     (row_obj->>'avg_error')::numeric ASC,
                     (row_obj->>'completed_count')::int DESC
        ),
        '[]'::jsonb
    )
    INTO result
    FROM (
        SELECT jsonb_build_object(
            'user_id', p.user_id,
            'display_name', COALESCE(pr.psn_online_id, pr.display_name, 'Player'),
            'avatar_url', pr.avatar_url,
            'completed_count', COUNT(*)::int,
            'perfect_count', COUNT(*) FILTER (WHERE p.predicted_score = ug.actual_metascore)::int,
            'avg_error', ROUND(AVG(ABS(p.predicted_score - ug.actual_metascore))::numeric, 2),
            'qualified', (COUNT(*) >= min_required),
            'min_required', min_required
        ) AS row_obj
        FROM public.metascore_predictions p
        INNER JOIN public.upcoming_games ug ON ug.id = p.upcoming_game_id
        LEFT JOIN public.profiles pr ON pr.id = p.user_id
        LEFT JOIN public.privacy_settings ps ON ps.user_id = p.user_id
        WHERE ug.actual_metascore IS NOT NULL
          AND (period_days IS NULL OR ug.score_verified_at >= now() - make_interval(days => period_days))
          AND COALESCE(ps.is_profile_public, true) = true
        GROUP BY p.user_id, pr.psn_online_id, pr.display_name, pr.avatar_url
    ) sub;

    RETURN result;
END;
$$;

-- 9. Explicit grants (never rely on 0003_rls_policies.sql blanket grants)
-- Only service_role can insert/update/delete upcoming_games and arena_settings.
GRANT SELECT ON TABLE public.arena_settings TO anon, authenticated;
GRANT SELECT ON TABLE public.upcoming_games TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.metascore_predictions TO authenticated;
GRANT ALL ON TABLE public.arena_settings, public.upcoming_games, public.metascore_predictions TO service_role;

GRANT EXECUTE ON FUNCTION public.get_upcoming_game_stats(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_upcoming_games_community_summary() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_game_prediction_results(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_prediction_leaderboard(INTEGER) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
