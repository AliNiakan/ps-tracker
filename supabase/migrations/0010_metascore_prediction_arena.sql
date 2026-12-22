-- PS Tracker: Upcoming Games & Metascore Prediction Arena
-- Separate from Phase 3 personal Expectation vs. Reality (user_games.predicted_rating 1-10).
-- Predicts professional critics' Metacritic Metascore (0-100) for upcoming PlayStation games.

-- 1. Admin role table (server-side protected; never rely on UI-only checks)
CREATE TABLE IF NOT EXISTS public.app_admins (
    user_id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.app_admins ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Admins read own row" ON public.app_admins;
CREATE POLICY "Admins read own row" ON public.app_admins
    FOR SELECT TO authenticated
    USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION public.is_app_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.app_admins WHERE user_id = auth.uid()
    );
$$;

-- 2. Configurable Arena settings (e.g., leaderboard minimum completed predictions)
CREATE TABLE IF NOT EXISTS public.arena_settings (
    id INTEGER PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    leaderboard_min_completed INTEGER NOT NULL DEFAULT 3 CHECK (leaderboard_min_completed >= 1),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO public.arena_settings (id, leaderboard_min_completed)
VALUES (1, 3)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.arena_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read arena settings" ON public.arena_settings;
CREATE POLICY "Public read arena settings" ON public.arena_settings
    FOR SELECT TO anon, authenticated
    USING (true);

DROP POLICY IF EXISTS "Admin update arena settings" ON public.arena_settings;
CREATE POLICY "Admin update arena settings" ON public.arena_settings
    FOR UPDATE TO authenticated
    USING (public.is_app_admin())
    WITH CHECK (public.is_app_admin());

-- 3. Upcoming PlayStation Games catalog (cached from RAWG/IGDB or verified admin entry)
CREATE TABLE IF NOT EXISTS public.upcoming_games (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    external_source TEXT NOT NULL DEFAULT 'rawg' CHECK (external_source IN ('rawg', 'igdb', 'manual')),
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
    verified_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    synced_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_upcoming_games_source_ext UNIQUE (external_source, external_id)
);

CREATE INDEX IF NOT EXISTS idx_upcoming_games_status ON public.upcoming_games (prediction_status);
CREATE INDEX IF NOT EXISTS idx_upcoming_games_release ON public.upcoming_games (release_date NULLS LAST);

ALTER TABLE public.upcoming_games ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read upcoming games" ON public.upcoming_games;
CREATE POLICY "Public read upcoming games" ON public.upcoming_games
    FOR SELECT TO anon, authenticated
    USING (true);

DROP POLICY IF EXISTS "Admin manage upcoming games" ON public.upcoming_games;
CREATE POLICY "Admin manage upcoming games" ON public.upcoming_games
    FOR ALL TO authenticated
    USING (public.is_app_admin())
    WITH CHECK (public.is_app_admin());

-- 4. Community Metascore Predictions (one active prediction per user per game, 0-100)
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

-- 5. Automatic lock trigger when a verified Metascore is recorded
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

-- 6. Anonymous aggregate stats RPC (never exposes private user profiles)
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
        'median', PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY predicted_score),
        'min_score', MIN(predicted_score),
        'max_score', MAX(predicted_score)
    )
    FROM public.metascore_predictions
    WHERE upcoming_game_id = target_game_id;
$$;

-- 7. Accuracy Leaderboard RPC (ranks by lowest MAE; enforces configurable min threshold)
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

    SELECT COALESCE(jsonb_agg(row_obj ORDER BY row_obj->>'qualified' DESC, (row_obj->>'avg_error')::numeric ASC, (row_obj->>'completed_count')::int DESC), '[]'::jsonb)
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

-- 8. Admin-only RPC to record a verified Metacritic critic score
CREATE OR REPLACE FUNCTION public.record_verified_metascore(
    target_game_id UUID,
    score INTEGER,
    source_name TEXT,
    source_url TEXT
)
RETURNS public.upcoming_games
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    updated public.upcoming_games;
BEGIN
    IF NOT public.is_app_admin() THEN
        RAISE EXCEPTION 'Admin privileges required to record verified Metascore';
    END IF;
    IF score < 0 OR score > 100 THEN
        RAISE EXCEPTION 'Metascore must be between 0 and 100';
    END IF;

    UPDATE public.upcoming_games
    SET actual_metascore = score,
        score_source = source_name,
        score_source_url = source_url,
        score_verified_at = now(),
        verified_by = auth.uid(),
        prediction_status = 'metascore_available',
        updated_at = now()
    WHERE id = target_game_id
    RETURNING * INTO updated;

    RETURN updated;
END;
$$;

-- 9. Explicit grants (never rely on 0003_rls_policies.sql blanket grants)
GRANT SELECT ON TABLE public.arena_settings TO anon, authenticated;
GRANT UPDATE ON TABLE public.arena_settings TO authenticated;
GRANT SELECT ON TABLE public.app_admins TO authenticated;
GRANT SELECT ON TABLE public.upcoming_games TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.upcoming_games TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.metascore_predictions TO authenticated;
GRANT ALL ON TABLE public.app_admins, public.arena_settings, public.upcoming_games, public.metascore_predictions TO service_role;

GRANT EXECUTE ON FUNCTION public.is_app_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_upcoming_game_stats(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_prediction_leaderboard(INTEGER) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_verified_metascore(UUID, INTEGER, TEXT, TEXT) TO authenticated;

NOTIFY pgrst, 'reload schema';
