-- PS Tracker: Complete Combined Supabase Setup Script
-- Paste this entire file into Supabase Dashboard -> SQL Editor -> Run

-- PS Tracker: Initial Database Schema (PostgreSQL / Supabase)
-- Enables UUID generation and sets up normalized tables with indexes & constraints.

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. Games Catalog (canonical metadata cached from external providers or manual entry)
CREATE TABLE IF NOT EXISTS public.games (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    slug TEXT UNIQUE,
    title TEXT NOT NULL,
    cover_url TEXT,
    backdrop_url TEXT,
    release_date DATE,
    platforms TEXT[] NOT NULL DEFAULT ARRAY['PS5'],
    genres TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],
    developer TEXT,
    publisher TEXT,
    summary TEXT,
    source TEXT NOT NULL DEFAULT 'manual', -- 'rawg', 'psn', 'curated', 'manual'
    external_id TEXT,
    psn_np_comm_id TEXT,
    metacritic_score INTEGER CHECK (metacritic_score IS NULL OR (metacritic_score >= 0 AND metacritic_score <= 100)),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_games_title ON public.games USING gin (to_tsvector('english', title));
CREATE INDEX IF NOT EXISTS idx_games_psn_comm ON public.games (psn_np_comm_id) WHERE psn_np_comm_id IS NOT NULL;
DROP INDEX IF EXISTS public.idx_games_source_ext;
ALTER TABLE public.games DROP CONSTRAINT IF EXISTS uq_games_source_ext;
ALTER TABLE public.games ADD CONSTRAINT uq_games_source_ext UNIQUE (source, external_id);

-- 2. User Profiles
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    username TEXT UNIQUE NOT NULL CHECK (char_length(username) >= 3 AND char_length(username) <= 32),
    display_name TEXT NOT NULL CHECK (char_length(display_name) >= 1 AND char_length(display_name) <= 60),
    psn_online_id TEXT,
    avatar_url TEXT,
    cover_url TEXT,
    bio TEXT DEFAULT '',
    favorite_game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
    favorite_genre TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_profiles_username ON public.profiles (lower(username));
CREATE INDEX IF NOT EXISTS idx_profiles_psn_id ON public.profiles (lower(psn_online_id)) WHERE psn_online_id IS NOT NULL;

-- 3. Privacy Settings (Public by default for new accounts per spec)
CREATE TABLE IF NOT EXISTS public.privacy_settings (
    user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    is_profile_public BOOLEAN NOT NULL DEFAULT true,
    allow_friends_when_private BOOLEAN NOT NULL DEFAULT true,
    show_library BOOLEAN NOT NULL DEFAULT true,
    show_trophies BOOLEAN NOT NULL DEFAULT true,
    show_reviews BOOLEAN NOT NULL DEFAULT true,
    show_activity BOOLEAN NOT NULL DEFAULT true,
    show_friends BOOLEAN NOT NULL DEFAULT true,
    show_stats BOOLEAN NOT NULL DEFAULT true,
    show_profile_details BOOLEAN NOT NULL DEFAULT true,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 4. User Preferences
CREATE TABLE IF NOT EXISTS public.user_preferences (
    user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    auto_sync_psn BOOLEAN NOT NULL DEFAULT false,
    sync_interval_hours INTEGER NOT NULL DEFAULT 12 CHECK (sync_interval_hours >= 1 AND sync_interval_hours <= 168),
    default_platform TEXT NOT NULL DEFAULT 'PS5',
    default_activity_visibility TEXT NOT NULL DEFAULT 'friends' CHECK (default_activity_visibility IN ('public', 'friends', 'private')),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 5. Connected PlayStation Accounts (Publicly safe metadata only; secrets stay server-side)
CREATE TABLE IF NOT EXISTS public.connected_accounts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    provider TEXT NOT NULL DEFAULT 'psn' CHECK (provider IN ('psn')),
    account_id TEXT,
    online_id TEXT NOT NULL,
    avatar_url TEXT,
    about_me TEXT,
    is_plus BOOLEAN,
    trophy_level INTEGER NOT NULL DEFAULT 1,
    trophy_progress INTEGER NOT NULL DEFAULT 0,
    platinum_count INTEGER NOT NULL DEFAULT 0,
    gold_count INTEGER NOT NULL DEFAULT 0,
    silver_count INTEGER NOT NULL DEFAULT 0,
    bronze_count INTEGER NOT NULL DEFAULT 0,
    is_verified BOOLEAN NOT NULL DEFAULT false,
    sync_status TEXT NOT NULL DEFAULT 'idle' CHECK (sync_status IN ('idle', 'syncing', 'success', 'error')),
    sync_error TEXT,
    last_synced_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, provider)
);

-- 6. Server-only PSN Credentials (NEVER exposed to Flutter client via RLS)
CREATE TABLE IF NOT EXISTS public.psn_server_credentials (
    user_id UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
    access_token TEXT,
    refresh_token TEXT,
    expires_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 7. User Game Library
CREATE TABLE IF NOT EXISTS public.user_games (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'none' CHECK (
        status IN ('none', 'playing', 'completed', 'platinumed', 'dropped', 'on_hold', 'backlog', 'want_to_play', 'replaying')
    ),
    is_manual_status BOOLEAN NOT NULL DEFAULT false,
    platform TEXT NOT NULL DEFAULT 'PS5',
    numeric_rating NUMERIC(3, 1) CHECK (numeric_rating IS NULL OR (numeric_rating >= 1.0 AND numeric_rating <= 10.0 AND mod(numeric_rating * 2, 1) = 0)),
    tier TEXT CHECK (tier IS NULL OR tier IN ('GOAT', 'S', 'A', 'B', 'C', 'D')),
    playtime_minutes INTEGER CHECK (playtime_minutes IS NULL OR playtime_minutes >= 0),
    last_played_at TIMESTAMPTZ,
    earned_platinum INTEGER NOT NULL DEFAULT 0,
    earned_gold INTEGER NOT NULL DEFAULT 0,
    earned_silver INTEGER NOT NULL DEFAULT 0,
    earned_bronze INTEGER NOT NULL DEFAULT 0,
    total_platinum INTEGER NOT NULL DEFAULT 0,
    total_gold INTEGER NOT NULL DEFAULT 0,
    total_silver INTEGER NOT NULL DEFAULT 0,
    total_bronze INTEGER NOT NULL DEFAULT 0,
    trophy_progress INTEGER NOT NULL DEFAULT 0 CHECK (trophy_progress >= 0 AND trophy_progress <= 100),
    is_psn_verified BOOLEAN NOT NULL DEFAULT false,
    psn_np_comm_id TEXT,
    notes TEXT DEFAULT '',
    started_at DATE,
    completed_at DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, game_id)
);

CREATE INDEX IF NOT EXISTS idx_user_games_user ON public.user_games (user_id, status);
CREATE INDEX IF NOT EXISTS idx_user_games_rating ON public.user_games (user_id, numeric_rating DESC NULLS LAST);

-- 8. Game Trophies & User Trophy Progress
CREATE TABLE IF NOT EXISTS public.game_trophies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    game_id UUID NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
    psn_trophy_id INTEGER NOT NULL,
    trophy_group_id TEXT NOT NULL DEFAULT 'default',
    trophy_type TEXT NOT NULL CHECK (trophy_type IN ('platinum', 'gold', 'silver', 'bronze')),
    name TEXT NOT NULL,
    detail TEXT DEFAULT '',
    icon_url TEXT,
    rarity_percent NUMERIC(5, 2),
    is_hidden BOOLEAN NOT NULL DEFAULT false,
    UNIQUE (game_id, trophy_group_id, psn_trophy_id)
);

CREATE TABLE IF NOT EXISTS public.user_trophies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_trophy_id UUID NOT NULL REFERENCES public.game_trophies(id) ON DELETE CASCADE,
    earned BOOLEAN NOT NULL DEFAULT false,
    earned_at TIMESTAMPTZ,
    is_psn_verified BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, game_trophy_id)
);

CREATE INDEX IF NOT EXISTS idx_user_trophies_user ON public.user_trophies (user_id, earned, earned_at DESC);

-- 9. Featured Trophies (Profile Platinum / Trophy Showcase)
CREATE TABLE IF NOT EXISTS public.featured_trophies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
    game_title TEXT NOT NULL,
    trophy_name TEXT NOT NULL,
    trophy_type TEXT NOT NULL DEFAULT 'platinum' CHECK (trophy_type IN ('platinum', 'gold', 'silver', 'bronze')),
    icon_url TEXT,
    game_cover_url TEXT,
    rarity_percent NUMERIC(5, 2),
    earned_at TIMESTAMPTZ,
    display_order INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 10. Game Reviews
CREATE TABLE IF NOT EXISTS public.game_reviews (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
    numeric_rating NUMERIC(3, 1) CHECK (numeric_rating IS NULL OR (numeric_rating >= 1.0 AND numeric_rating <= 10.0 AND mod(numeric_rating * 2, 1) = 0)),
    tier TEXT CHECK (tier IS NULL OR tier IN ('GOAT', 'S', 'A', 'B', 'C', 'D')),
    title TEXT NOT NULL CHECK (char_length(title) >= 1 AND char_length(title) <= 140),
    body TEXT NOT NULL CHECK (char_length(body) >= 1),
    has_spoilers BOOLEAN NOT NULL DEFAULT false,
    is_featured BOOLEAN NOT NULL DEFAULT false,
    reviewed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, game_id)
);

CREATE INDEX IF NOT EXISTS idx_game_reviews_game ON public.game_reviews (game_id, reviewed_at DESC);

-- 11. Game Rankings (Custom Tier List Ordering)
CREATE TABLE IF NOT EXISTS public.game_rankings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
    tier TEXT NOT NULL CHECK (tier IN ('GOAT', 'S', 'A', 'B', 'C', 'D')),
    rank_position INTEGER NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, game_id)
);

CREATE INDEX IF NOT EXISTS idx_game_rankings_user_tier ON public.game_rankings (user_id, tier, rank_position);

-- 12. Can't Wait For (Anticipated / Unreleased Games)
CREATE TABLE IF NOT EXISTS public.anticipated_games (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
    title TEXT NOT NULL,
    cover_url TEXT,
    expected_release_date DATE,
    release_window_label TEXT,
    platform TEXT NOT NULL DEFAULT 'PS5',
    priority INTEGER NOT NULL DEFAULT 3 CHECK (priority >= 1 AND priority <= 5),
    notes TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 13. Want to Play (Released Games Backlog / Wishlist)
CREATE TABLE IF NOT EXISTS public.want_to_play (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
    platform TEXT NOT NULL DEFAULT 'PS5',
    priority INTEGER NOT NULL DEFAULT 3 CHECK (priority >= 1 AND priority <= 5),
    notes TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, game_id)
);

-- 14. Replay List
CREATE TABLE IF NOT EXISTS public.replay_list (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
    sort_order INTEGER NOT NULL DEFAULT 0,
    reason TEXT DEFAULT '',
    target_date DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, game_id)
);

-- 15. Game of the Year (per year)
CREATE TABLE IF NOT EXISTS public.game_of_the_year (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    year INTEGER NOT NULL CHECK (year >= 1994 AND year <= 2100),
    game_id UUID NOT NULL REFERENCES public.games(id) ON DELETE CASCADE,
    notes TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, year)
);

-- 16. Gaming Goals
CREATE TABLE IF NOT EXISTS public.gaming_goals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    goal_type TEXT NOT NULL DEFAULT 'custom' CHECK (goal_type IN ('platinum_count', 'complete_count', 'trophy_count', 'finish_game', 'custom')),
    target_value INTEGER NOT NULL DEFAULT 1 CHECK (target_value >= 1),
    current_value INTEGER NOT NULL DEFAULT 0 CHECK (current_value >= 0),
    target_game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
    deadline DATE,
    is_completed BOOLEAN NOT NULL DEFAULT false,
    completed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 17. Gaming Journal
CREATE TABLE IF NOT EXISTS public.gaming_journal (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
    game_title TEXT NOT NULL,
    entry_date DATE NOT NULL DEFAULT CURRENT_DATE,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    image_url TEXT,
    notes TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_gaming_journal_user_date ON public.gaming_journal (user_id, entry_date DESC);

-- 18. Friend Requests
CREATE TABLE IF NOT EXISTS public.friend_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sender_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    receiver_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'rejected', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (sender_id <> receiver_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_pending_friend_request
    ON public.friend_requests (LEAST(sender_id, receiver_id), GREATEST(sender_id, receiver_id))
    WHERE status = 'pending';

-- 19. Friendships (symmetric pair rows managed via SECURITY DEFINER RPC)
CREATE TABLE IF NOT EXISTS public.friendships (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    friend_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (user_id <> friend_id),
    UNIQUE (user_id, friend_id)
);

CREATE INDEX IF NOT EXISTS idx_friendships_user ON public.friendships (user_id);

-- 20. Blocked Users
CREATE TABLE IF NOT EXISTS public.blocked_users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    blocker_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    blocked_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (blocker_id <> blocked_id),
    UNIQUE (blocker_id, blocked_id)
);

-- 21. Social Activity Feed
CREATE TABLE IF NOT EXISTS public.activities (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    activity_type TEXT NOT NULL CHECK (
        activity_type IN ('earned_platinum', 'completed_game', 'started_game', 'rated_game', 'published_review', 'updated_goty', 'reached_goal')
    ),
    game_id UUID REFERENCES public.games(id) ON DELETE SET NULL,
    target_id UUID,
    summary TEXT NOT NULL,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    visibility TEXT NOT NULL DEFAULT 'friends' CHECK (visibility IN ('public', 'friends', 'private')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_activities_feed ON public.activities (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_activities_user ON public.activities (user_id, created_at DESC);

-- 22. In-App Notifications
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    actor_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    notification_type TEXT NOT NULL CHECK (
        notification_type IN ('friend_request', 'friend_accepted', 'new_friendship', 'social_activity', 'goal_milestone', 'psn_sync')
    ),
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    reference_id TEXT,
    is_read BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_unread ON public.notifications (user_id, is_read, created_at DESC);

-- PS Tracker: Database Functions, Triggers, and Friend/Privacy Helpers

-- Generic updated_at trigger
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_games_updated_at ON public.games;
CREATE TRIGGER trg_games_updated_at BEFORE UPDATE ON public.games FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_profiles_updated_at ON public.profiles;
CREATE TRIGGER trg_profiles_updated_at BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_privacy_updated_at ON public.privacy_settings;
CREATE TRIGGER trg_privacy_updated_at BEFORE UPDATE ON public.privacy_settings FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_prefs_updated_at ON public.user_preferences;
CREATE TRIGGER trg_prefs_updated_at BEFORE UPDATE ON public.user_preferences FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_connected_updated_at ON public.connected_accounts;
CREATE TRIGGER trg_connected_updated_at BEFORE UPDATE ON public.connected_accounts FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_user_games_updated_at ON public.user_games;
CREATE TRIGGER trg_user_games_updated_at BEFORE UPDATE ON public.user_games FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_reviews_updated_at ON public.game_reviews;
CREATE TRIGGER trg_reviews_updated_at BEFORE UPDATE ON public.game_reviews FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_rankings_updated_at ON public.game_rankings;
CREATE TRIGGER trg_rankings_updated_at BEFORE UPDATE ON public.game_rankings FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
DROP TRIGGER IF EXISTS trg_friend_requests_updated_at ON public.friend_requests;
CREATE TRIGGER trg_friend_requests_updated_at BEFORE UPDATE ON public.friend_requests FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Automatically provision profile, privacy_settings (public by default), and user_preferences on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    base_username TEXT;
    final_username TEXT;
    display TEXT;
BEGIN
    base_username := regexp_replace(
        lower(coalesce(NEW.raw_user_meta_data->>'username', split_part(NEW.email, '@', 1), 'player')),
        '[^a-z0-9_]', '', 'g'
    );
    IF char_length(base_username) < 3 THEN
        base_username := 'player';
    END IF;
    final_username := left(base_username, 24) || '_' || substr(replace(NEW.id::text, '-', ''), 1, 6);
    display := coalesce(NEW.raw_user_meta_data->>'display_name', NEW.raw_user_meta_data->>'username', split_part(NEW.email, '@', 1), 'PS Player');

    INSERT INTO public.profiles (id, username, display_name)
    VALUES (NEW.id, final_username, left(display, 60))
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO public.privacy_settings (user_id, is_profile_public)
    VALUES (NEW.id, true)
    ON CONFLICT (user_id) DO NOTHING;

    INSERT INTO public.user_preferences (user_id)
    VALUES (NEW.id)
    ON CONFLICT (user_id) DO NOTHING;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Privacy & Social Helpers (Security Definer to evaluate RLS cleanly)
CREATE OR REPLACE FUNCTION public.is_blocked(user_a UUID, user_b UUID)
RETURNS BOOLEAN
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF user_a IS NULL OR user_b IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.blocked_users
        WHERE (blocker_id = user_a AND blocked_id = user_b)
           OR (blocker_id = user_b AND blocked_id = user_a)
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.are_friends(user_a UUID, user_b UUID)
RETURNS BOOLEAN
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF user_a IS NULL OR user_b IS NULL THEN
        RETURN false;
    END IF;
    RETURN EXISTS (
        SELECT 1 FROM public.friendships
        WHERE user_id = user_a AND friend_id = user_b
    );
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.can_view_section(viewer_id UUID, owner_id UUID, section_name TEXT)
RETURNS BOOLEAN
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    ps public.privacy_settings%ROWTYPE;
    friends BOOLEAN;
BEGIN
    IF owner_id IS NULL THEN
        RETURN false;
    END IF;

    IF viewer_id = owner_id THEN
        RETURN true;
    END IF;

    IF viewer_id IS NOT NULL AND public.is_blocked(viewer_id, owner_id) THEN
        RETURN false;
    END IF;

    SELECT * INTO ps FROM public.privacy_settings WHERE user_id = owner_id;
    IF NOT FOUND THEN
        RETURN true;
    END IF;

    friends := public.are_friends(viewer_id, owner_id);

    IF NOT ps.is_profile_public THEN
        IF NOT (ps.allow_friends_when_private AND friends) THEN
            RETURN false;
        END IF;
    END IF;

    CASE section_name
        WHEN 'profile' THEN RETURN ps.show_profile_details;
        WHEN 'library' THEN RETURN ps.show_library;
        WHEN 'trophies' THEN RETURN ps.show_trophies;
        WHEN 'reviews' THEN RETURN ps.show_reviews;
        WHEN 'activity' THEN RETURN ps.show_activity;
        WHEN 'friends' THEN RETURN ps.show_friends;
        WHEN 'stats' THEN RETURN ps.show_stats;
        ELSE RETURN ps.is_profile_public;
    END CASE;
END;
$$ LANGUAGE plpgsql;

-- Friend Request Acceptance RPC
CREATE OR REPLACE FUNCTION public.accept_friend_request(request_id UUID)
RETURNS VOID
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    req public.friend_requests%ROWTYPE;
    accepter_name TEXT;
BEGIN
    SELECT * INTO req FROM public.friend_requests WHERE id = request_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Friend request not found';
    END IF;

    IF req.receiver_id <> auth.uid() THEN
        RAISE EXCEPTION 'Only the recipient can accept a friend request';
    END IF;

    IF req.status <> 'pending' THEN
        RAISE EXCEPTION 'Friend request is no longer pending';
    END IF;

    IF public.is_blocked(req.sender_id, req.receiver_id) THEN
        RAISE EXCEPTION 'Cannot accept request between blocked users';
    END IF;

    UPDATE public.friend_requests SET status = 'accepted' WHERE id = request_id;

    INSERT INTO public.friendships (user_id, friend_id)
    VALUES (req.sender_id, req.receiver_id), (req.receiver_id, req.sender_id)
    ON CONFLICT (user_id, friend_id) DO NOTHING;

    SELECT display_name INTO accepter_name FROM public.profiles WHERE id = req.receiver_id;

    INSERT INTO public.notifications (user_id, actor_id, notification_type, title, body, reference_id)
    VALUES (
        req.sender_id,
        req.receiver_id,
        'friend_accepted',
        'Friend Request Accepted',
        coalesce(accepter_name, 'A player') || ' accepted your friend request.',
        req.receiver_id::text
    );
END;
$$ LANGUAGE plpgsql;

-- Remove Friend RPC
CREATE OR REPLACE FUNCTION public.remove_friend(target_user_id UUID)
RETURNS VOID
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    DELETE FROM public.friendships
    WHERE (user_id = auth.uid() AND friend_id = target_user_id)
       OR (user_id = target_user_id AND friend_id = auth.uid());
END;
$$ LANGUAGE plpgsql;

-- Block User RPC
CREATE OR REPLACE FUNCTION public.block_user(target_user_id UUID)
RETURNS VOID
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF target_user_id = auth.uid() THEN
        RAISE EXCEPTION 'Cannot block yourself';
    END IF;

    INSERT INTO public.blocked_users (blocker_id, blocked_id)
    VALUES (auth.uid(), target_user_id)
    ON CONFLICT (blocker_id, blocked_id) DO NOTHING;

    DELETE FROM public.friendships
    WHERE (user_id = auth.uid() AND friend_id = target_user_id)
       OR (user_id = target_user_id AND friend_id = auth.uid());

    UPDATE public.friend_requests
    SET status = 'cancelled'
    WHERE status = 'pending'
      AND ((sender_id = auth.uid() AND receiver_id = target_user_id)
        OR (sender_id = target_user_id AND receiver_id = auth.uid()));
END;
$$ LANGUAGE plpgsql;

-- PS Tracker: Row Level Security (RLS) Policies
-- Enforces profile & granular section privacy at the PostgreSQL layer.

ALTER TABLE public.games ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.privacy_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.connected_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.psn_server_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_games ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_trophies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_trophies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.featured_trophies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_rankings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.anticipated_games ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.want_to_play ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.replay_list ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_of_the_year ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gaming_goals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gaming_journal ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friend_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.blocked_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.activities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

-- Games catalog: readable by all, authenticated users can insert/update game metadata
CREATE POLICY "Games are readable by everyone" ON public.games FOR SELECT USING (true);
CREATE POLICY "Authenticated users can insert games" ON public.games FOR INSERT TO authenticated WITH CHECK (true);
CREATE POLICY "Authenticated users can update games" ON public.games FOR UPDATE TO authenticated USING (true);

-- Game trophies metadata: readable by everyone
CREATE POLICY "Game trophies readable by all" ON public.game_trophies FOR SELECT USING (true);

-- Profiles: respect privacy + blocks
CREATE POLICY "Profiles viewable per privacy" ON public.profiles
    FOR SELECT USING (
        id = auth.uid()
        OR (NOT public.is_blocked(auth.uid(), id) AND public.can_view_section(auth.uid(), id, 'profile'))
    );
CREATE POLICY "Users manage own profile" ON public.profiles
    FOR ALL USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

-- Privacy settings & Preferences: owner only
CREATE POLICY "Owner reads/writes own privacy" ON public.privacy_settings
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Owner reads/writes own preferences" ON public.user_preferences
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Connected accounts: owner writes, viewable when trophies/profile allowed
CREATE POLICY "Connected accounts viewable per privacy" ON public.connected_accounts
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'trophies'));
CREATE POLICY "Owner manages own connected accounts" ON public.connected_accounts
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- PSN Server Credentials: ZERO client access (only service_role in Edge Functions)
-- With RLS enabled and no policies, anon/authenticated roles have zero access.

-- User Games
CREATE POLICY "User games viewable per library privacy" ON public.user_games
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'library'));
CREATE POLICY "Owner manages own library" ON public.user_games
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- User Trophies & Featured Trophies
CREATE POLICY "User trophies viewable per trophy privacy" ON public.user_trophies
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'trophies'));
CREATE POLICY "Owner manages own trophies" ON public.user_trophies
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Featured trophies viewable per trophy privacy" ON public.featured_trophies
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'trophies'));
CREATE POLICY "Owner manages own featured trophies" ON public.featured_trophies
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Reviews
CREATE POLICY "Reviews viewable per review privacy" ON public.game_reviews
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'reviews'));
CREATE POLICY "Owner manages own reviews" ON public.game_reviews
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Rankings
CREATE POLICY "Rankings viewable per library privacy" ON public.game_rankings
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'library'));
CREATE POLICY "Owner manages own rankings" ON public.game_rankings
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Anticipated, Want to Play, Replay List, GOTY
CREATE POLICY "Anticipated viewable per library privacy" ON public.anticipated_games
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'library'));
CREATE POLICY "Owner manages anticipated games" ON public.anticipated_games
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Want to play viewable per library privacy" ON public.want_to_play
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'library'));
CREATE POLICY "Owner manages want to play" ON public.want_to_play
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Replay list viewable per library privacy" ON public.replay_list
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'library'));
CREATE POLICY "Owner manages replay list" ON public.replay_list
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "GOTY viewable per profile privacy" ON public.game_of_the_year
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'profile'));
CREATE POLICY "Owner manages GOTY" ON public.game_of_the_year
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Gaming Goals & Journal
CREATE POLICY "Goals viewable per stats privacy" ON public.gaming_goals
    FOR SELECT USING (public.can_view_section(auth.uid(), user_id, 'stats'));
CREATE POLICY "Owner manages goals" ON public.gaming_goals
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Journal is owner private" ON public.gaming_journal
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Friend Requests
CREATE POLICY "Participants view friend requests" ON public.friend_requests
    FOR SELECT USING (auth.uid() = sender_id OR auth.uid() = receiver_id);
CREATE POLICY "Sender creates friend request when unblocked" ON public.friend_requests
    FOR INSERT TO authenticated
    WITH CHECK (
        auth.uid() = sender_id
        AND sender_id <> receiver_id
        AND NOT public.is_blocked(sender_id, receiver_id)
    );
CREATE POLICY "Participants update friend request" ON public.friend_requests
    FOR UPDATE USING (auth.uid() = sender_id OR auth.uid() = receiver_id);

-- Friendships
CREATE POLICY "Friendships viewable per friends privacy" ON public.friendships
    FOR SELECT USING (
        auth.uid() = user_id
        OR auth.uid() = friend_id
        OR public.can_view_section(auth.uid(), user_id, 'friends')
    );

-- Blocked Users
CREATE POLICY "Blocker manages blocked list" ON public.blocked_users
    FOR ALL USING (auth.uid() = blocker_id) WITH CHECK (auth.uid() = blocker_id);

-- Activities
CREATE POLICY "Activities viewable per visibility and privacy" ON public.activities
    FOR SELECT USING (
        auth.uid() = user_id
        OR (
            public.can_view_section(auth.uid(), user_id, 'activity')
            AND (
                visibility = 'public'
                OR (visibility = 'friends' AND public.are_friends(auth.uid(), user_id))
            )
        )
    );
CREATE POLICY "Owner manages own activities" ON public.activities
    FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- Notifications
CREATE POLICY "Owner reads/updates own notifications" ON public.notifications
    FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Owner marks own notifications read" ON public.notifications
    FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Authenticated users can send allowed notifications" ON public.notifications
    FOR INSERT TO authenticated
    WITH CHECK (auth.uid() = actor_id OR auth.uid() = user_id);

-- Explicit schema, table, and function grants for anon, authenticated & service_role (RLS enforces row access)
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO service_role;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated, service_role;
REVOKE ALL ON TABLE public.psn_server_credentials FROM anon, authenticated;
GRANT ALL ON TABLE public.psn_server_credentials TO service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO anon, authenticated, service_role;

-- Enable Realtime on notifications and activities (idempotent)
DO $$
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.activities;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- PS Tracker: Supabase Storage Buckets & Policies
-- Sensible 2MB file size limits and image-only MIME types.

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
    ('avatars', 'avatars', true, 2097152, ARRAY['image/png', 'image/jpeg', 'image/webp']),
    ('covers', 'covers', true, 3145728, ARRAY['image/png', 'image/jpeg', 'image/webp']),
    ('journal-images', 'journal-images', false, 3145728, ARRAY['image/png', 'image/jpeg', 'image/webp'])
ON CONFLICT (id) DO NOTHING;

-- Avatars: public read, user writes into /{user_id}/...
CREATE POLICY "Public read avatars" ON storage.objects
    FOR SELECT USING (bucket_id = 'avatars');
CREATE POLICY "Users upload own avatar" ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Users update own avatar" ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Users delete own avatar" ON storage.objects
    FOR DELETE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

-- Covers: public read, user writes into /{user_id}/...
CREATE POLICY "Public read covers" ON storage.objects
    FOR SELECT USING (bucket_id = 'covers');
CREATE POLICY "Users upload own cover" ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'covers' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Users update own cover" ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'covers' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "Users delete own cover" ON storage.objects
    FOR DELETE TO authenticated
    USING (bucket_id = 'covers' AND (storage.foldername(name))[1] = auth.uid()::text);

-- Journal images: private to owner
CREATE POLICY "Users manage own journal images" ON storage.objects
    FOR ALL TO authenticated
    USING (bucket_id = 'journal-images' AND (storage.foldername(name))[1] = auth.uid()::text)
    WITH CHECK (bucket_id = 'journal-images' AND (storage.foldername(name))[1] = auth.uid()::text);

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

