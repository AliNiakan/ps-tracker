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
