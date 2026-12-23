-- PS Tracker: Persistent GOTY nominee -> canonical game & artwork mapping
-- Resolves each nominee once globally (independent of whether the user owns it)
-- and prevents repeated external RAWG lookups on every screen visit.

ALTER TABLE IF EXISTS public.official_goty_nominees
    ADD COLUMN IF NOT EXISTS canonical_game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS external_provider TEXT,
    ADD COLUMN IF NOT EXISTS external_game_id TEXT,
    ADD COLUMN IF NOT EXISTS artwork_url TEXT,
    ADD COLUMN IF NOT EXISTS artwork_status TEXT NOT NULL DEFAULT 'pending'
        CHECK (artwork_status IN ('pending', 'verified', 'missing')),
    ADD COLUMN IF NOT EXISTS artwork_verified_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_official_goty_artwork_status
    ON public.official_goty_nominees (artwork_status);

NOTIFY pgrst, 'reload schema';
