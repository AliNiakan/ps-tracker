-- PS Tracker: Per-user Metascore predictions list RPC for Profile & Friend Profile screens.
-- Owners can always view their own predictions; other viewers only see them when the
-- user's profile is public (privacy_settings.is_profile_public = true).

CREATE OR REPLACE FUNCTION public.get_user_metascore_predictions(target_user_id UUID)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT CASE
        WHEN auth.uid() = target_user_id
             OR COALESCE(
                (SELECT ps.is_profile_public
                 FROM public.privacy_settings ps
                 WHERE ps.user_id = target_user_id),
                true
             ) = true
        THEN COALESCE(
            (
                SELECT jsonb_agg(
                    jsonb_build_object(
                        'id', p.id,
                        'upcoming_game_id', p.upcoming_game_id,
                        'title', ug.title,
                        'cover_url', ug.cover_url,
                        'release_date', ug.release_date,
                        'release_window', ug.release_window,
                        'is_tba', ug.is_tba,
                        'prediction_status', ug.prediction_status,
                        'predicted_score', p.predicted_score,
                        'actual_metascore', ug.actual_metascore,
                        'error', CASE
                            WHEN ug.actual_metascore IS NOT NULL
                            THEN ABS(p.predicted_score - ug.actual_metascore)
                            ELSE NULL
                        END,
                        'is_locked', p.is_locked,
                        'updated_at', p.updated_at
                    )
                    ORDER BY (ug.actual_metascore IS NOT NULL) DESC, p.updated_at DESC
                )
                FROM public.metascore_predictions p
                INNER JOIN public.upcoming_games ug ON ug.id = p.upcoming_game_id
                WHERE p.user_id = target_user_id
            ),
            '[]'::jsonb
        )
        ELSE '[]'::jsonb
    END;
$$;

GRANT EXECUTE ON FUNCTION public.get_user_metascore_predictions(UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
