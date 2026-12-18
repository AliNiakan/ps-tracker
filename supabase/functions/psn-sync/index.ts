// Supabase Edge Function: psn-sync
// Uses unofficial PlayStation Network endpoints via psn-api.
// Secrets and tokens are stored ONLY server-side in public.psn_server_credentials.
// Deploy: supabase functions deploy psn-sync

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

    // Verify caller identity using their JWT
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

    const adminClient = createClient(supabaseUrl, supabaseServiceKey);
    const payload = await req.json();
    const action = String(payload?.action ?? "sync");

    if (action === "disconnect") {
      await adminClient.from("psn_server_credentials").delete().eq("user_id", user.id);
      await adminClient
        .from("connected_accounts")
        .delete()
        .eq("user_id", user.id)
        .eq("provider", "psn");

      return jsonResponse({ status: "disconnected" });
    }

    let accessToken = "";
    let refreshToken = "";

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
      refreshToken = auth.refreshToken;
      const expiresAt = new Date(Date.now() + auth.expiresIn * 1000).toISOString();

      await adminClient.from("psn_server_credentials").upsert({
        user_id: user.id,
        access_token: accessToken,
        refresh_token: refreshToken,
        expires_at: expiresAt,
      });
    } else {
      const { data: creds } = await adminClient
        .from("psn_server_credentials")
        .select("*")
        .eq("user_id", user.id)
        .maybeSingle();

      if (!creds?.refresh_token) {
        return jsonResponse(
          { error: "No active PSN session found. Reconnect with a fresh NPSSO token." },
          400,
        );
      }

      const isExpired = !creds.expires_at || new Date(creds.expires_at).getTime() <= Date.now() + 60_000;
      if (isExpired) {
        const refreshed = await exchangeRefreshTokenForAuthTokens(creds.refresh_token);
        accessToken = refreshed.accessToken;
        refreshToken = refreshed.refreshToken ?? creds.refresh_token;
        const expiresAt = new Date(Date.now() + refreshed.expiresIn * 1000).toISOString();
        await adminClient.from("psn_server_credentials").upsert({
          user_id: user.id,
          access_token: accessToken,
          refresh_token: refreshToken,
          expires_at: expiresAt,
        });
      } else {
        accessToken = creds.access_token;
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
      const [titleTrophiesRes, earnedRes] = await Promise.all([
        getTitleTrophies(authorization, npCommunicationId, "all", { npServiceName }),
        getUserTrophiesEarnedForTitle(authorization, "me", npCommunicationId, "all", { npServiceName }),
      ]);

      const earnedMap = new Map<number, { earned: boolean; earnedDateTime?: string; rarity?: string; earnedRate?: string }>();
      for (const et of earnedRes.trophies ?? []) {
        earnedMap.set(et.trophyId, {
          earned: Boolean(et.earned),
          earnedDateTime: et.earnedDateTime,
          rarity: et.trophyEarnedRate,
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
              is_psn_verified: true,
            },
            { onConflict: "user_id,game_trophy_id" },
          );
          syncedTrophies++;
        }
      }

      return jsonResponse({ status: "ok", synced_trophies: syncedTrophies });
    }

    // Full profile + trophy + title sync
    const authorization = { accessToken };
    const summary = await getUserTrophyProfileSummary(authorization, "me");

    // Attempt to fetch profile details; respect privacy restrictions gracefully
    let onlineId = "PSN Player";
    let avatarUrl: string | null = null;
    let aboutMe: string | null = null;
    let isPlus: boolean | null = null;
    const warnings: string[] = [];

    try {
      const titlesPreview = await getUserTitles(authorization, "me", { limit: 1 });
      // Extract account id / online id safely if available
      if (summary?.accountId) {
        try {
          // Some accounts expose public profile via onlineId after lookup
          const played = await getUserPlayedGames(authorization, "me", { limit: 5 });
          void played;
        } catch {
          warnings.push("Playtime data is restricted or unavailable for some titles.");
        }
      }
      void titlesPreview;
    } catch {
      warnings.push("Could not read extended profile metadata due to Sony privacy or endpoint changes.");
    }

    // Check if caller passed known onlineId hint during connect or fetch existing
    if (payload?.onlineIdHint) {
      try {
        const prof = await getProfileFromUserName(authorization, String(payload.onlineIdHint));
        onlineId = prof.profile.onlineId ?? String(payload.onlineIdHint);
        avatarUrl = prof.profile.avatarUrls?.[0]?.avatarUrl ?? null;
        aboutMe = prof.profile.aboutMe ?? null;
        isPlus = Boolean(prof.profile.plus);
      } catch {
        onlineId = String(payload.onlineIdHint);
        warnings.push("PSN profile lookup restricted by PlayStation privacy settings.");
      }
    }

    const earned = summary.earnedTrophies;
    await adminClient.from("connected_accounts").upsert(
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

    await adminClient
      .from("profiles")
      .update({ psn_online_id: onlineId })
      .eq("id", user.id);

    // Sync trophy titles
    const titlesRes = await getUserTitles(authorization, "me", { limit: 100 });
    const playtimeMap = new Map<string, number>();
    try {
      const playedGamesRes = await getUserPlayedGames(authorization, "me", { limit: 100 });
      for (const pg of playedGamesRes.titles ?? []) {
        const mins = parseIsoDurationMinutes(pg.playDuration);
        if (pg.name && mins !== null) {
          playtimeMap.set(pg.name.toLowerCase(), mins);
        }
      }
    } catch {
      warnings.push("Playtime endpoint unavailable; syncing trophy data only.");
    }

    let syncedGames = 0;
    for (const title of titlesRes.trophyTitles ?? []) {
      const titleName = title.trophyTitleName ?? "Unknown Title";
      const platform = title.trophyTitlePlatform?.split(",")[0]?.trim() || "PS5";

      const { data: gameRow } = await adminClient
        .from("games")
        .upsert(
          {
            title: titleName,
            cover_url: title.trophyTitleIconUrl ?? null,
            platforms: title.trophyTitlePlatform?.split(",").map((p: string) => p.trim()) ?? ["PS5"],
            source: "psn",
            external_id: title.npCommunicationId,
            psn_np_comm_id: title.npCommunicationId,
          },
          { onConflict: "source,external_id" },
        )
        .select("id")
        .single();

      if (gameRow) {
        const e = title.earnedTrophies;
        const d = title.definedTrophies;
        const status = (e?.platinum ?? 0) > 0
          ? "platinumed"
          : (title.progress ?? 0) === 100
          ? "completed"
          : "playing";

        const { data: existing } = await adminClient
          .from("user_games")
          .select("id, status, numeric_rating, tier, notes")
          .eq("user_id", user.id)
          .eq("game_id", gameRow.id)
          .maybeSingle();

        await adminClient.from("user_games").upsert(
          {
            user_id: user.id,
            game_id: gameRow.id,
            status: existing?.status ?? status,
            platform,
            numeric_rating: existing?.numeric_rating ?? null,
            tier: existing?.tier ?? null,
            notes: existing?.notes ?? "",
            playtime_minutes: playtimeMap.get(titleName.toLowerCase()) ?? null,
            last_played_at: title.lastUpdatedDateTime ?? null,
            earned_platinum: e?.platinum ?? 0,
            earned_gold: e?.gold ?? 0,
            earned_silver: e?.silver ?? 0,
            earned_bronze: e?.bronze ?? 0,
            total_platinum: d?.platinum ?? 0,
            total_gold: d?.gold ?? 0,
            total_silver: d?.silver ?? 0,
            total_bronze: d?.bronze ?? 0,
            trophy_progress: title.progress ?? 0,
            is_psn_verified: true,
            psn_np_comm_id: title.npCommunicationId,
          },
          { onConflict: "user_id,game_id" },
        );
        syncedGames++;
      }
    }

    return jsonResponse({
      status: "ok",
      online_id: onlineId,
      synced_games: syncedGames,
      warnings,
    });
  } catch (err) {
    const message = err instanceof Error ? err.message : "PSN sync failed";
    return jsonResponse(
      {
        error: message,
        limitation:
          "PlayStation Network integration relies on unofficial endpoints (psn-api) and requires a valid NPSSO session token.",
      },
      500,
    );
  }
});
