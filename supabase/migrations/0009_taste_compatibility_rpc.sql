-- PS Tracker: Taste Compatibility RPC (App Friends Only + Privacy Enforced)
-- Enforces friendship and privacy settings server-side before exposing ratings.

CREATE OR REPLACE FUNCTION public.get_friend_compatibility(target_friend_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    viewer_id UUID := auth.uid();
    is_friend BOOLEAN;
    can_view_lib BOOLEAN;
    can_view_stats BOOLEAN;
    shared_json JSONB;
    recs_json JSONB;
BEGIN
    IF viewer_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required';
    END IF;

    IF viewer_id = target_friend_id THEN
        RAISE EXCEPTION 'Cannot compare taste with yourself';
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM public.friendships
        WHERE user_id = viewer_id AND friend_id = target_friend_id
    ) INTO is_friend;

    IF NOT is_friend THEN
        RETURN jsonb_build_object(
            'allowed', false,
            'reason', 'Taste compatibility is available for App Friends only.',
            'shared_games', '[]'::jsonb,
            'recommendations', '[]'::jsonb
        );
    END IF;

    SELECT COALESCE(public.can_view_section(viewer_id, target_friend_id, 'library'), false)
        INTO can_view_lib;
    SELECT COALESCE(public.can_view_section(viewer_id, target_friend_id, 'stats'), false)
        INTO can_view_stats;

    IF NOT can_view_lib OR NOT can_view_stats THEN
        RETURN jsonb_build_object(
            'allowed', false,
            'reason', 'This friend keeps their library or stats private.',
            'shared_games', '[]'::jsonb,
            'recommendations', '[]'::jsonb
        );
    END IF;

    SELECT COALESCE(
        jsonb_agg(
            jsonb_build_object(
                'game_id', g.id,
                'title', g.title,
                'cover_url', g.cover_url,
                'my_rating', me.numeric_rating,
                'friend_rating', fr.numeric_rating
            )
            ORDER BY abs(me.numeric_rating - fr.numeric_rating) DESC, g.title ASC
        ),
        '[]'::jsonb
    )
    INTO shared_json
    FROM public.user_games me
    INNER JOIN public.user_games fr
        ON fr.game_id = me.game_id
       AND fr.user_id = target_friend_id
       AND fr.numeric_rating IS NOT NULL
    INNER JOIN public.games g
        ON g.id = me.game_id
    WHERE me.user_id = viewer_id
      AND me.numeric_rating IS NOT NULL;

    SELECT COALESCE(
        jsonb_agg(rec_row),
        '[]'::jsonb
    )
    INTO recs_json
    FROM (
        SELECT jsonb_build_object(
            'game_id', g.id,
            'title', g.title,
            'cover_url', g.cover_url,
            'friend_rating', fr.numeric_rating
        ) AS rec_row
        FROM public.user_games fr
        INNER JOIN public.games g ON g.id = fr.game_id
        WHERE fr.user_id = target_friend_id
          AND fr.numeric_rating IS NOT NULL
          AND NOT EXISTS (
              SELECT 1
              FROM public.user_games me
              WHERE me.user_id = viewer_id
                AND me.game_id = fr.game_id
          )
        ORDER BY fr.numeric_rating DESC, g.title ASC
        LIMIT 10
    ) sub;

    RETURN jsonb_build_object(
        'allowed', true,
        'shared_games', shared_json,
        'recommendations', recs_json
    );
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_friend_compatibility(UUID) TO authenticated;

NOTIFY pgrst, 'reload schema';
