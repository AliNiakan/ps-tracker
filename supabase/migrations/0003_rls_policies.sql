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
