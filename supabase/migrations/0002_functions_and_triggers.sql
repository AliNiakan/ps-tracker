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
