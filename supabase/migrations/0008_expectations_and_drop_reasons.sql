-- PS Tracker: Expectation vs. Reality & Drop Reason Insights
-- Adds nullable columns for Phase 3 (pre-play predicted rating, lock state)
-- and Phase 4 (optional drop reason & prompt dismissal).

ALTER TABLE public.user_games
    ADD COLUMN IF NOT EXISTS predicted_rating NUMERIC(3,1),
    ADD COLUMN IF NOT EXISTS predicted_rating_locked BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS predicted_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS drop_reason TEXT,
    ADD COLUMN IF NOT EXISTS drop_reason_note TEXT,
    ADD COLUMN IF NOT EXISTS drop_prompt_dismissed_at TIMESTAMPTZ;

ALTER TABLE public.user_games DROP CONSTRAINT IF EXISTS user_games_predicted_rating_check;
ALTER TABLE public.user_games ADD CONSTRAINT user_games_predicted_rating_check CHECK (
    predicted_rating IS NULL OR (
        predicted_rating >= 1.0
        AND predicted_rating <= 10.0
        AND (predicted_rating * 2) = floor(predicted_rating * 2)
    )
);

ALTER TABLE public.user_games DROP CONSTRAINT IF EXISTS user_games_drop_reason_check;
ALTER TABLE public.user_games ADD CONSTRAINT user_games_drop_reason_check CHECK (
    drop_reason IS NULL OR drop_reason IN ('too_hard', 'got_boring', 'no_time', 'other')
);

NOTIFY pgrst, 'reload schema';
