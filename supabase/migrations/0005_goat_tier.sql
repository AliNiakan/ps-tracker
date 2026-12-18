-- Allow GOAT tier in user_games, game_reviews, and game_rankings
ALTER TABLE public.user_games DROP CONSTRAINT IF EXISTS user_games_tier_check;
ALTER TABLE public.user_games ADD CONSTRAINT user_games_tier_check
    CHECK (tier IS NULL OR tier IN ('GOAT', 'S', 'A', 'B', 'C', 'D'));

ALTER TABLE public.game_reviews DROP CONSTRAINT IF EXISTS game_reviews_tier_check;
ALTER TABLE public.game_reviews ADD CONSTRAINT game_reviews_tier_check
    CHECK (tier IS NULL OR tier IN ('GOAT', 'S', 'A', 'B', 'C', 'D'));

ALTER TABLE public.game_rankings DROP CONSTRAINT IF EXISTS game_rankings_tier_check;
ALTER TABLE public.game_rankings ADD CONSTRAINT game_rankings_tier_check
    CHECK (tier IN ('GOAT', 'S', 'A', 'B', 'C', 'D'));
