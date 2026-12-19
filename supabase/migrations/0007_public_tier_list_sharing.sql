-- PS Tracker: Public Shareable Tier Lists
-- Stores an opt-in read-only snapshot of a user's Tier List so public links
-- never expose private profiles, emails, user_games, or privacy_settings rows.

CREATE TABLE IF NOT EXISTS public.shared_tier_lists (
    user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    share_token TEXT UNIQUE NOT NULL CHECK (char_length(share_token) >= 12 AND char_length(share_token) <= 64),
    is_enabled BOOLEAN NOT NULL DEFAULT false,
    owner_display_name TEXT NOT NULL DEFAULT 'PS Player',
    owner_avatar_url TEXT,
    tiers_snapshot JSONB NOT NULL DEFAULT '[]'::jsonb,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_shared_tier_lists_token
    ON public.shared_tier_lists (share_token)
    WHERE is_enabled = true;

ALTER TABLE public.shared_tier_lists ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read enabled shared tier lists" ON public.shared_tier_lists;
CREATE POLICY "Public read enabled shared tier lists" ON public.shared_tier_lists
    FOR SELECT
    TO anon, authenticated
    USING (is_enabled = true OR auth.uid() = user_id);

DROP POLICY IF EXISTS "Owner insert own shared tier list" ON public.shared_tier_lists;
CREATE POLICY "Owner insert own shared tier list" ON public.shared_tier_lists
    FOR INSERT
    TO authenticated
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Owner update own shared tier list" ON public.shared_tier_lists;
CREATE POLICY "Owner update own shared tier list" ON public.shared_tier_lists
    FOR UPDATE
    TO authenticated
    USING (auth.uid() = user_id)
    WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Owner delete own shared tier list" ON public.shared_tier_lists;
CREATE POLICY "Owner delete own shared tier list" ON public.shared_tier_lists
    FOR DELETE
    TO authenticated
    USING (auth.uid() = user_id);

-- Explicit table grants required because 0003_rls_policies.sql only granted
-- privileges on tables that existed before migration 0007.
GRANT SELECT ON TABLE public.shared_tier_lists TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.shared_tier_lists TO authenticated;
GRANT ALL ON TABLE public.shared_tier_lists TO service_role;

NOTIFY pgrst, 'reload schema';
