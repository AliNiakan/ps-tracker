// Supabase Edge Function: psn-sync
// Supports:
// 1. Smooth 1-step public PSN Online ID sync + optional About Me verification (using server PSN_SERVICE_NPSSO secret)
// 2. Advanced personal NPSSO sync (for private PSN profiles)
// Secrets and tokens remain strictly server-side.
// Deploy: npx supabase functions deploy psn-sync --yes

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.47.10";
import {
  exchangeNpssoForAccessCode,
  exchangeAccessCodeForAuthTokens,
  exchangeRefreshTokenForAuthTokens,
  getUserTrophyProfileSummary,
  getUserTitles,
  getProfileFromUserName,
  getTitleTrophies,
  getUserTrophiesEarnedForTitle,
  getUserPlayedGames,
} from "npm:psn-api@2.12.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function parseIsoDurationMinutes(iso?: string): number | null {
  if (!iso) return null;
  const match = iso.match(/PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?/);
  if (!match) return null;
  const hours = Number(match[1] ?? 0);
  const mins = Number(match[2] ?? 0);
  return hours * 60 + mins;
}

function verificationCodeForUser(userId: string): string {
  return `PST-${userId.replaceAll("-", "").slice(0, 6).toUpperCase()}`;
}

async function getServiceAuthTokens(): Promise<{ accessToken: string } | null> {
  const serviceNpsso = Deno.env.get("PSN_SERVICE_NPSSO")?.trim() ?? "";
  if (serviceNpsso.length < 20) return null;
  const accessCode = await exchangeNpssoForAccessCode(serviceNpsso);
  const auth = await exchangeAccessCodeForAuthTokens(accessCode);
  return { accessToken: auth.accessToken };
}

function pickBestAvatarUrl(
  avatarUrls?: Array<{ size?: string; avatarUrl?: string }>,
): string | null {
  if (!avatarUrls || avatarUrls.length === 0) return null;
  const preferred =
    avatarUrls.find((a) => a.size?.toLowerCase() === "xl")?.avatarUrl ??
    avatarUrls.find((a) => a.size?.toLowerCase() === "l")?.avatarUrl ??
    avatarUrls[avatarUrls.length - 1]?.avatarUrl ??
    avatarUrls[0]?.avatarUrl;
  return preferred ? preferred.replace(/^http:\/\//i, "https://") : null;
}

async function syncAppProfileIdentity(
  dbClient: ReturnType<typeof createClient>,
  userId: string,
  onlineId: string,
  avatarUrl: string | null,
  aboutMe: string | null,
) {
  const { data: currentProf } = await dbClient
    .from("profiles")
    .select("avatar_url, bio")
    .eq("id", userId)
    .maybeSingle();

  const updatePayload: Record<string, unknown> = {
    psn_online_id: onlineId,
    display_name: onlineId,
  };

  const currentAvatar = currentProf?.avatar_url as string | null;
  if (
    avatarUrl &&
    (!currentAvatar ||
      currentAvatar.includes("playstation.net") ||
      currentAvatar.includes("playstation.com"))
  ) {
    updatePayload.avatar_url = avatarUrl;
  }

  const currentBio = (currentProf?.bio as string | null) ?? "";
  if (!currentBio.trim() && aboutMe && aboutMe.trim()) {
    updatePayload.bio = aboutMe.trim();
  }

  await dbClient.from("profiles").update(updatePayload).eq("id", userId);

  // Also align @username with the PSN Online ID if available
  const cleanUsername = onlineId.toLowerCase().replace(/[^a-z0-9_]/g, "_").slice(0, 30);
  if (cleanUsername.length >= 3) {
    await dbClient
      .from("profiles")
      .update({ username: cleanUsername })
      .eq("id", userId);
  }
}

function cleanTitleForSearch(title: string): string {
  return title
    .replace(/[™®©]/g, "")
    .replace(/\s*\([^)]*\)\s*/g, " ")
    .replace(/\s*[-–:]\s*(Trophies|PS4|PS5|Digital|Standard|Deluxe|Edition).*$/i, "")
    .trim();
}

async function fetchPosterFromWikipedia(title: string): Promise<string | null> {
  try {
    const cleaned = cleanTitleForSearch(title);
    if (!cleaned) return null;
    const searchUrl =
      `https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(`${cleaned} video game`)}&format=json&srlimit=1`;
    const searchRes = await fetch(searchUrl, {
      headers: { "User-Agent": "PS-Tracker/1.0" },
      signal: AbortSignal.timeout(3500),
    });
    if (!searchRes.ok) return null;
    const searchJson = await searchRes.json();
    const pageTitle = searchJson?.query?.search?.[0]?.title as string | undefined;
    if (!pageTitle) return null;

    const summaryRes = await fetch(
      `https://en.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(pageTitle)}`,
      {
        headers: { "User-Agent": "PS-Tracker/1.0" },
        signal: AbortSignal.timeout(3500),
      },
    );
    if (!summaryRes.ok) return null;
    const summaryJson = await summaryRes.json();
    const img = (summaryJson?.thumbnail?.source ?? summaryJson?.originalimage?.source) as string | undefined;
    if (!img) return null;
    // Prefer vertical/poster cover art over generic wide screenshots if available
    return img.replace(/^http:\/\//i, "https://");
  } catch {
    return null;
  }
}

async function syncGamesForTarget(
  dbClient: ReturnType<typeof createClient>,
  authorization: { accessToken: string },
  appUserId: string,
  psnTargetAccountId: string,
  isVerified: boolean,
  warnings: string[],
): Promise<number> {
  const titlesRes = await getUserTitles(authorization, psnTargetAccountId, { limit: 100 });
  if (!titlesRes.trophyTitles || titlesRes.trophyTitles.length === 0) {
    warnings.push("PlayStation returned 0 trophy titles (check PSN Gaming History / Trophy privacy settings).");
    return 0;
  }

  const playtimeMap = new Map<string, number>();
  const playedCoverMap = new Map<string, string>();
  const playedDateMap = new Map<string, string>();
  try {
    const playedGamesRes = await getUserPlayedGames(authorization, psnTargetAccountId, { limit: 100 });
    for (const pg of playedGamesRes.titles ?? []) {
      const key = pg.name?.toLowerCase();
      if (!key) continue;
      const mins = parseIsoDurationMinutes(pg.playDuration);
      if (mins !== null) playtimeMap.set(key, mins);
      if (pg.imageUrl) {
        playedCoverMap.set(key, pg.imageUrl.replace(/^http:\/\//i, "https://"));
      }
      if (pg.lastPlayedDateTime) {
        playedDateMap.set(key, pg.lastPlayedDateTime);
      }
    }
  } catch {
    warnings.push("Playtime data is restricted or unavailable for this PSN account.");
  }

  const titles = titlesRes.trophyTitles ?? [];
  // Fetch vertical poster covers from Wikipedia for the top 18 most recently played games in parallel
  const posterMap = new Map<string, string>();
  const topForPosters = titles.slice(0, 18);
  await Promise.all(
    topForPosters.map(async (t) => {
      const name = t.trophyTitleName ?? "";
      if (!name) return;
      const poster = await fetchPosterFromWikipedia(name);
      if (poster) posterMap.set(t.npCommunicationId, poster);
    }),
  );

  let syncedGames = 0;
  for (const title of titles) {
    const titleName = title.trophyTitleName ?? "Unknown Title";
    const key = titleName.toLowerCase();
    const platform = title.trophyTitlePlatform?.split(",")[0]?.trim() || "PS5";
    const fallbackIcon = title.trophyTitleIconUrl?.replace(/^http:\/\//i, "https://") ?? null;
    const resolvedCover = posterMap.get(title.npCommunicationId) ?? playedCoverMap.get(key) ?? fallbackIcon;
    const resolvedLastPlayed = playedDateMap.get(key) ?? title.lastUpdatedDateTime ?? null;

    const { data: existingGame } = await dbClient
      .from("games")
      .select("id, cover_url")
      .eq("source", "psn")
      .eq("external_id", title.npCommunicationId)
      .maybeSingle();

    let gameId = existingGame?.id as string | undefined;
    if (gameId) {
      const existingCover = existingGame?.cover_url as string | null;
      const bestCover =
        posterMap.get(title.npCommunicationId) ??
        (existingCover && !existingCover.includes("trophy") ? existingCover : resolvedCover);
      await dbClient
        .from("games")
        .update({
          title: titleName,
          cover_url: bestCover,
          platforms: title.trophyTitlePlatform?.split(",").map((p: string) => p.trim()) ?? ["PS5"],
          psn_np_comm_id: title.npCommunicationId,
        })
        .eq("id", gameId);
    } else {
      const { data: insertedGame, error: gameErr } = await dbClient
        .from("games")
        .insert({
          title: titleName,
          cover_url: resolvedCover,
          platforms: title.trophyTitlePlatform?.split(",").map((p: string) => p.trim()) ?? ["PS5"],
          source: "psn",
          external_id: title.npCommunicationId,
          psn_np_comm_id: title.npCommunicationId,
        })
        .select("id")
        .single();
      if (gameErr) {
        warnings.push(`Game insert failed for ${titleName}: ${gameErr.message}`);
      }
      gameId = insertedGame?.id;
    }

    if (gameId) {
      const e = title.earnedTrophies;
      const d = title.definedTrophies;
      const earnedPlat = e?.platinum ?? 0;
      const earnedGold = e?.gold ?? 0;
      const earnedSilver = e?.silver ?? 0;
      const earnedBronze = e?.bronze ?? 0;
      const totalEarned = earnedPlat + earnedGold + earnedSilver + earnedBronze;
      const progress = title.progress ?? 0;

      // Classify status strictly: Platinum > Completed (100% without Plat) > Playing (>0% / earned trophies) > No Status (0%)
      const derivedStatus = earnedPlat > 0
        ? "platinumed"
        : progress === 100
        ? "completed"
        : (progress > 0 || totalEarned > 0)
        ? "playing"
        : "none";

      let existing: {
        id: string;
        status: string | null;
        is_manual_status?: boolean | null;
        numeric_rating: number | null;
        tier: string | null;
        notes: string | null;
      } | null = null;

      const { data: existingWithManual, error: selectErr } = await dbClient
        .from("user_games")
        .select("id, status, is_manual_status, numeric_rating, tier, notes")
        .eq("user_id", appUserId)
        .eq("game_id", gameId)
        .maybeSingle();

      if (selectErr) {
        // Fallback if migration 0006 has not been applied yet
        const { data: existingBasic } = await dbClient
          .from("user_games")
          .select("id, status, numeric_rating, tier, notes")
          .eq("user_id", appUserId)
          .eq("game_id", gameId)
          .maybeSingle();
        existing = existingBasic;
      } else {
        existing = existingWithManual;
      }

      const isManual = existing?.is_manual_status === true;
      // Preserve explicit manual user status (unless PSN confirms Platinum earned),
      // and do not let legacy auto-synced 0% 'playing' rows stay 'playing'.
      let nextStatus = isManual && existing?.status ? existing.status : derivedStatus;
      if (earnedPlat > 0) {
        nextStatus = "platinumed";
      }

      const basePayload = {
        user_id: appUserId,
        game_id: gameId,
        status: nextStatus,
        platform,
        numeric_rating: existing?.numeric_rating ?? null,
        tier: existing?.tier ?? null,
        notes: existing?.notes ?? "",
        playtime_minutes: playtimeMap.get(key) ?? null,
        last_played_at: resolvedLastPlayed,
        earned_platinum: earnedPlat,
        earned_gold: earnedGold,
        earned_silver: earnedSilver,
        earned_bronze: earnedBronze,
        total_platinum: d?.platinum ?? 0,
        total_gold: d?.gold ?? 0,
        total_silver: d?.silver ?? 0,
        total_bronze: d?.bronze ?? 0,
        trophy_progress: progress,
        is_psn_verified: isVerified,
        psn_np_comm_id: title.npCommunicationId,
      };

      let { error: ugErr } = await dbClient
        .from("user_games")
        .upsert(basePayload, { onConflict: "user_id,game_id" });

      if (ugErr && nextStatus === "none") {
        // Pre-0006 schema fallback: never classify 0% titles as 'playing'
        const retry = await dbClient
          .from("user_games")
          .upsert({ ...basePayload, status: "backlog" }, { onConflict: "user_id,game_id" });
        ugErr = retry.error;
      }
      if (ugErr) {
        warnings.push(`Failed saving ${titleName}: ${ugErr.message}`);
      } else {
        syncedGames++;
      }
    }
  }
  return syncedGames;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "Missing Authorization header" }, 401);
    }

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const {
      data: { user },
      error: userError,
    } = await userClient.auth.getUser();

    if (userError || !user) {
      return jsonResponse({ error: "Unauthorized user session" }, 401);
    }

    // Use userClient (authenticated under RLS) for user-owned tables, and adminClient for server-only tables
    const dbClient = userClient;
    const adminClient = createClient(supabaseUrl, supabaseServiceKey);
    const payload = await req.json();
    const action = String(payload?.action ?? "sync");
    const verifyCode = verificationCodeForUser(user.id);

    // Ensure profile row exists even if user registered before SQL migrations ran
    const fallbackUsername = `player_${user.id.replaceAll("-", "").slice(0, 8)}`;
    await dbClient.from("profiles").upsert(
      {
        id: user.id,
        username: fallbackUsername,
        display_name: user.email?.split("@")[0] ?? "PS Player",
      },
      { onConflict: "id", ignoreDuplicates: true },
    );
    await dbClient.from("privacy_settings").upsert(
      { user_id: user.id, is_profile_public: true },
      { onConflict: "user_id", ignoreDuplicates: true },
    );
    await dbClient.from("user_preferences").upsert(
      { user_id: user.id },
      { onConflict: "user_id", ignoreDuplicates: true },
    );

    if (action === "disconnect") {
      await adminClient.from("psn_server_credentials").delete().eq("user_id", user.id);
      await dbClient
        .from("connected_accounts")
        .delete()
        .eq("user_id", user.id)
        .eq("provider", "psn");

      return jsonResponse({ status: "disconnected" });
    }

    // 1. Smooth 1-step Public Online ID connect / verify / refresh
    if (action === "connect_by_online_id" || action === "verify_about_me") {
      let targetOnlineId = String(payload?.onlineId ?? "").trim();
      if (!targetOnlineId) {
        const { data: existingConn } = await dbClient
          .from("connected_accounts")
          .select("online_id")
          .eq("user_id", user.id)
          .eq("provider", "psn")
          .maybeSingle();
        targetOnlineId = existingConn?.online_id ?? "";
      }

      if (!targetOnlineId) {
        return jsonResponse({ error: "Please enter a PlayStation Online ID." }, 400);
      }

      const serviceAuth = await getServiceAuthTokens();
      if (!serviceAuth) {
        return jsonResponse(
          {
            error:
              "1-step Online ID lookup requires PSN_SERVICE_NPSSO to be set in Supabase Edge Function secrets, or use Advanced Personal NPSSO Sync below.",
            code: "SERVICE_NPSSO_MISSING",
          },
          400,
        );
      }

      const prof = await getProfileFromUserName(serviceAuth, targetOnlineId);
      const accountId = prof.profile.accountId;
      const resolvedOnlineId = prof.profile.onlineId ?? targetOnlineId;
      const avatarUrl = pickBestAvatarUrl(prof.profile.avatarUrls);
      const aboutMe = prof.profile.aboutMe ?? "";
      const isPlus = Boolean(prof.profile.plus);
      const isVerified = aboutMe.toUpperCase().includes(verifyCode);

      const warnings: string[] = [];
      let trophyLevel = 1;
      let trophyProgress = 0;
      let plat = 0;
      let gold = 0;
      let silver = 0;
      let bronze = 0;
      let syncedGames = 0;

      try {
        const summary = await getUserTrophyProfileSummary(serviceAuth, accountId);
        trophyLevel = summary.trophyLevel ?? 1;
        trophyProgress = summary.progress ?? 0;
        plat = summary.earnedTrophies?.platinum ?? 0;
        gold = summary.earnedTrophies?.gold ?? 0;
        silver = summary.earnedTrophies?.silver ?? 0;
        bronze = summary.earnedTrophies?.bronze ?? 0;
      } catch {
        warnings.push("Trophy summary is private on this PSN account. Set PSN trophy privacy to Anyone to sync.");
      }

      try {
        syncedGames = await syncGamesForTarget(
          dbClient,
          serviceAuth,
          user.id,
          accountId,
          isVerified,
          warnings,
        );
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        warnings.push(`Could not sync game library (${msg}). Ensure PSN trophy/game history is set to Anyone.`);
      }

      const { error: connErr } = await dbClient.from("connected_accounts").upsert(
        {
          user_id: user.id,
          provider: "psn",
          account_id: accountId,
          online_id: resolvedOnlineId,
          avatar_url: avatarUrl,
          about_me: aboutMe,
          is_plus: isPlus,
          trophy_level: trophyLevel,
          trophy_progress: trophyProgress,
          platinum_count: plat,
          gold_count: gold,
          silver_count: silver,
          bronze_count: bronze,
          is_verified: isVerified,
          sync_status: "success",
          sync_error: warnings.length > 0 ? warnings.join(" ") : null,
          last_synced_at: new Date().toISOString(),
        },
        { onConflict: "user_id,provider" },
      );
      if (connErr) {
        return jsonResponse({ error: `Database save failed: ${connErr.message}` }, 500);
      }

      await syncAppProfileIdentity(
        dbClient,
        user.id,
        resolvedOnlineId,
        avatarUrl,
        aboutMe,
      );

      return jsonResponse({
        status: "ok",
        online_id: resolvedOnlineId,
        is_verified: isVerified,
        verification_code: verifyCode,
        synced_games: syncedGames,
        warnings,
      });
    }

    // 2. Personal NPSSO Connect / Sync / Refresh
    let accessToken = "";
    let usingServiceFallback = false;

    if (action === "connect") {
      const npsso = String(payload?.npsso ?? "").trim();
      if (npsso.length < 20) {
        return jsonResponse(
          { error: "Invalid NPSSO token format. Copy the 64-character NPSSO value after signing in at playstation.com." },
          400,
        );
      }

      const accessCode = await exchangeNpssoForAccessCode(npsso);
      const auth = await exchangeAccessCodeForAuthTokens(accessCode);
      accessToken = auth.accessToken;
      const expiresAt = new Date(Date.now() + auth.expiresIn * 1000).toISOString();

      await adminClient.from("psn_server_credentials").upsert({
        user_id: user.id,
        access_token: accessToken,
        refresh_token: auth.refreshToken,
        expires_at: expiresAt,
      });
    } else {
      const { data: creds } = await adminClient
        .from("psn_server_credentials")
        .select("*")
        .eq("user_id", user.id)
        .maybeSingle();

      if (creds?.refresh_token) {
        const isExpired = !creds.expires_at || new Date(creds.expires_at).getTime() <= Date.now() + 60_000;
        if (isExpired) {
          const refreshed = await exchangeRefreshTokenForAuthTokens(creds.refresh_token);
          accessToken = refreshed.accessToken;
          const expiresAt = new Date(Date.now() + refreshed.expiresIn * 1000).toISOString();
          await adminClient.from("psn_server_credentials").upsert({
            user_id: user.id,
            access_token: accessToken,
            refresh_token: refreshed.refreshToken ?? creds.refresh_token,
            expires_at: expiresAt,
          });
        } else {
          accessToken = creds.access_token;
        }
      } else {
        const serviceAuth = await getServiceAuthTokens();
        if (!serviceAuth) {
          return jsonResponse(
            { error: "No active PSN session found. Connect with your PSN Online ID or NPSSO token." },
            400,
          );
        }
        accessToken = serviceAuth.accessToken;
        usingServiceFallback = true;
      }
    }

    if (action === "get_title_trophies") {
      const npCommunicationId = String(payload?.npCommunicationId ?? "");
      const npServiceName = (payload?.npServiceName ?? "trophy") as "trophy" | "trophy2";
      const gameId = String(payload?.gameId ?? "");

      if (!npCommunicationId || !gameId) {
        return jsonResponse({ error: "npCommunicationId and gameId are required" }, 400);
      }

      const authorization = { accessToken };
      const { data: conn } = await adminClient
        .from("connected_accounts")
        .select("account_id")
        .eq("user_id", user.id)
        .eq("provider", "psn")
        .maybeSingle();
      const targetId = usingServiceFallback ? (conn?.account_id ?? "me") : "me";

      const [titleTrophiesRes, earnedRes] = await Promise.all([
        getTitleTrophies(authorization, npCommunicationId, "all", { npServiceName }),
        getUserTrophiesEarnedForTitle(authorization, targetId, npCommunicationId, "all", { npServiceName }),
      ]);

      const earnedMap = new Map<number, { earned: boolean; earnedDateTime?: string; earnedRate?: string }>();
      for (const et of earnedRes.trophies ?? []) {
        earnedMap.set(et.trophyId, {
          earned: Boolean(et.earned),
          earnedDateTime: et.earnedDateTime,
          earnedRate: et.trophyEarnedRate,
        });
      }

      let syncedTrophies = 0;
      for (const t of titleTrophiesRes.trophies ?? []) {
        const earnedInfo = earnedMap.get(t.trophyId);
        const rarityNum = earnedInfo?.earnedRate ? Number.parseFloat(earnedInfo.earnedRate) : null;

        const { data: trophyRow, error: trophyErr } = await adminClient
          .from("game_trophies")
          .upsert(
            {
              game_id: gameId,
              psn_trophy_id: t.trophyId,
              trophy_group_id: t.trophyGroupId ?? "default",
              trophy_type: t.trophyType,
              name: t.trophyName ?? `Trophy #${t.trophyId}`,
              detail: t.trophyDetail ?? "",
              icon_url: t.trophyIconUrl ?? null,
              rarity_percent: Number.isFinite(rarityNum) ? rarityNum : null,
              is_hidden: Boolean(t.trophyHidden),
            },
            { onConflict: "game_id,trophy_group_id,psn_trophy_id" },
          )
          .select("id")
          .single();

        if (!trophyErr && trophyRow) {
          await adminClient.from("user_trophies").upsert(
            {
              user_id: user.id,
              game_trophy_id: trophyRow.id,
              earned: Boolean(earnedInfo?.earned),
              earned_at: earnedInfo?.earnedDateTime ?? null,
              is_psn_verified: !usingServiceFallback,
            },
            { onConflict: "user_id,game_trophy_id" },
          );
          syncedTrophies++;
        }
      }

      return jsonResponse({ status: "ok", synced_trophies: syncedTrophies });
    }

    const authorization = { accessToken };
    if (usingServiceFallback) {
      const { data: conn } = await dbClient
        .from("connected_accounts")
        .select("online_id")
        .eq("user_id", user.id)
        .eq("provider", "psn")
        .maybeSingle();
      if (!conn?.online_id) {
        return jsonResponse({ error: "No PSN Online ID linked yet." }, 400);
      }
      // Delegate refresh to public online ID lookup
      const prof = await getProfileFromUserName(authorization, conn.online_id);
      const summary = await getUserTrophyProfileSummary(authorization, prof.profile.accountId);
      const isVerified = (prof.profile.aboutMe ?? "").toUpperCase().includes(verifyCode);
      const warnings: string[] = [];
      const syncedGames = await syncGamesForTarget(
        dbClient,
        authorization,
        user.id,
        prof.profile.accountId,
        isVerified,
        warnings,
      );
      const e = summary.earnedTrophies;
      const resolvedOnlineId = prof.profile.onlineId ?? conn.online_id;
      const resolvedAvatar = pickBestAvatarUrl(prof.profile.avatarUrls);
      const { error: refreshErr } = await dbClient.from("connected_accounts").upsert(
        {
          user_id: user.id,
          provider: "psn",
          account_id: prof.profile.accountId,
          online_id: resolvedOnlineId,
          avatar_url: resolvedAvatar,
          about_me: prof.profile.aboutMe ?? null,
          is_plus: Boolean(prof.profile.plus),
          trophy_level: summary.trophyLevel ?? 1,
          trophy_progress: summary.progress ?? 0,
          platinum_count: e?.platinum ?? 0,
          gold_count: e?.gold ?? 0,
          silver_count: e?.silver ?? 0,
          bronze_count: e?.bronze ?? 0,
          is_verified: isVerified,
          sync_status: "success",
          sync_error: warnings.length > 0 ? warnings.join(" ") : null,
          last_synced_at: new Date().toISOString(),
        },
        { onConflict: "user_id,provider" },
      );
      if (refreshErr) {
        return jsonResponse({ error: `Database save failed: ${refreshErr.message}` }, 500);
      }
      await syncAppProfileIdentity(
        dbClient,
        user.id,
        resolvedOnlineId,
        resolvedAvatar,
        prof.profile.aboutMe ?? null,
      );
      return jsonResponse({
        status: "ok",
        online_id: prof.profile.onlineId ?? conn.online_id,
        is_verified: isVerified,
        verification_code: verifyCode,
        synced_games: syncedGames,
        warnings,
      });
    }

    // Personal NPSSO "me" sync
    const summary = await getUserTrophyProfileSummary(authorization, "me");
    let onlineId = String(payload?.onlineIdHint ?? "PSN Player");
    let avatarUrl: string | null = null;
    let aboutMe: string | null = null;
    let isPlus: boolean | null = null;
    const warnings: string[] = [];

    if (payload?.onlineIdHint) {
      try {
        const prof = await getProfileFromUserName(authorization, String(payload.onlineIdHint));
        onlineId = prof.profile.onlineId ?? String(payload.onlineIdHint);
        avatarUrl = pickBestAvatarUrl(prof.profile.avatarUrls);
        aboutMe = prof.profile.aboutMe ?? null;
        isPlus = Boolean(prof.profile.plus);
      } catch {
        warnings.push("PSN profile lookup restricted by PlayStation privacy settings.");
      }
    }

    const earned = summary.earnedTrophies;
    const { error: meErr } = await dbClient.from("connected_accounts").upsert(
      {
        user_id: user.id,
        provider: "psn",
        account_id: summary.accountId ?? null,
        online_id: onlineId,
        avatar_url: avatarUrl,
        about_me: aboutMe,
        is_plus: isPlus,
        trophy_level: summary.trophyLevel ?? 1,
        trophy_progress: summary.progress ?? 0,
        platinum_count: earned?.platinum ?? 0,
        gold_count: earned?.gold ?? 0,
        silver_count: earned?.silver ?? 0,
        bronze_count: earned?.bronze ?? 0,
        is_verified: true,
        sync_status: "success",
        sync_error: warnings.length > 0 ? warnings.join(" ") : null,
        last_synced_at: new Date().toISOString(),
      },
      { onConflict: "user_id,provider" },
    );
    if (meErr) {
      return jsonResponse({ error: `Database save failed: ${meErr.message}` }, 500);
    }

    await syncAppProfileIdentity(
      dbClient,
      user.id,
      onlineId,
      avatarUrl,
      aboutMe,
    );

    const syncedGames = await syncGamesForTarget(
      dbClient,
      authorization,
      user.id,
      "me",
      true,
      warnings,
    );

    return jsonResponse({
      status: "ok",
      online_id: onlineId,
      is_verified: true,
      synced_games: syncedGames,
      warnings,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "PSN sync failed";
    return jsonResponse(
      {
        error: message,
        limitation:
          "PlayStation Network integration relies on unofficial endpoints (psn-api).",
      },
      500,
    );
  }
});
