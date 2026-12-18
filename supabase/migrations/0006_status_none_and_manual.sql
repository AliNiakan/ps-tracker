-- Allow 'none' (No Status) and track manual status overrides on user_games
ALTER TABLE public.user_games
    ADD COLUMN IF NOT EXISTS is_manual_status BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE public.user_games DROP CONSTRAINT IF EXISTS user_games_status_check;
ALTER TABLE public.user_games ADD CONSTRAINT user_games_status_check CHECK (
    status IN ('none', 'playing', 'completed', 'platinumed', 'dropped', 'on_hold', 'backlog', 'want_to_play', 'replaying')
);

ALTER TABLE public.user_games
    ALTER COLUMN status SET DEFAULT 'none';

-- Repair previously auto-synced 0% PSN titles that were mistakenly marked 'playing'
UPDATE public.user_games
SET status = 'none'
WHERE is_psn_verified = true
  AND is_manual_status = false
  AND status = 'playing'
  AND trophy_progress = 0
  AND (earned_platinum + earned_gold + earned_silver + earned_bronze) = 0;

-- Ensure earned Platinum titles never remain labeled simply 'completed'
UPDATE public.user_games
SET status = 'platinumed'
WHERE earned_platinum > 0
  AND status <> 'platinumed'
  AND is_manual_status = false;
