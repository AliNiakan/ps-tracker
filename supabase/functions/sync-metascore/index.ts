// Supabase Edge Function: sync-metascore
// Automatically retrieves verified Metacritic critic scores (0-100) from RAWG's dedicated
// `metacritic` field (NEVER RAWG's 1-5 user `rating`) using service_role.
// When a verified score is stored, the DB trigger automatically closes predictions and
// locks all existing user predictions for that game.
//
// Deploy: supabase functions deploy sync-metascore
// Schedule (optional): Supabase Cron calling POST /functions/v1/sync-metascore daily.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const RAWG_PS_PLATFORM_IDS = new Set<number>([187, 18, 16, 15, 27, 19, 17]);

function hasPlayStationPlatform(detail: Record<string, unknown>): boolean {
  const platforms = Array.isArray(detail.platforms) ? detail.platforms : [];
  return platforms.some((entry) => {
    const plat = (entry as { platform?: { id?: unknown; slug?: unknown; name?: unknown } })?.platform;
    const numId = typeof plat?.id === "number" ? plat.id : Number(plat?.id);
    if (Number.isFinite(numId) && RAWG_PS_PLATFORM_IDS.has(numId)) return true;
    const norm = String(plat?.slug ?? plat?.name ?? "")
      .trim()
      .toLowerCase()
      .replace(/[-_]+/g, " ");
    return (
      norm === "playstation 5" ||
      norm === "ps5" ||
      norm === "playstation 4" ||
      norm === "ps4" ||
      norm === "playstation 3" ||
      norm === "ps3" ||
      norm === "playstation 2" ||
      norm === "ps2" ||
      norm === "playstation" ||
      norm === "playstation 1" ||
      norm === "ps1" ||
      norm === "psx" ||
      norm === "psone" ||
      norm === "ps vita" ||
      norm === "psvita" ||
      norm === "playstation vita" ||
      norm === "psp" ||
      norm === "playstation portable"
    );
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const rawgKey = Deno.env.get("RAWG_API_KEY") ?? "";
  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

  if (!rawgKey) {
    return new Response(
      JSON.stringify({
        ok: false,
        checked: 0,
        updated: 0,
        message: "RAWG_API_KEY is not configured in Edge Function secrets.",
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }

  if (!supabaseUrl || !serviceKey) {
    return new Response(
      JSON.stringify({
        ok: false,
        message: "Supabase service environment is unavailable.",
      }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }

  try {
    const admin = createClient(supabaseUrl, serviceKey);

    // Optional single-game refresh via JSON body { upcoming_game_id }
    let targetGameId: string | null = null;
    if (req.method === "POST") {
      try {
        const body = await req.json();
        if (typeof body?.upcoming_game_id === "string" && body.upcoming_game_id.length > 0) {
          targetGameId = body.upcoming_game_id;
        }
      } catch {
        // Empty body means batch sync.
      }
    }

    let query = admin
      .from("upcoming_games")
      .select("id, external_id, title, platforms")
      .eq("external_source", "rawg")
      .is("actual_metascore", null)
      .limit(25);

    if (targetGameId) {
      query = query.eq("id", targetGameId);
    }

    const { data: pendingGames, error: fetchError } = await query;
    if (fetchError) {
      return new Response(
        JSON.stringify({ ok: false, error: fetchError.message }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    const games = Array.isArray(pendingGames) ? pendingGames : [];
    const updatedTitles: string[] = [];
    let metadataRefreshed = 0;

    for (const game of games) {
      const extId = String(game.external_id ?? "").trim();
      if (!extId) continue;

      try {
        const detailRes = await fetch(
          `https://api.rawg.io/api/games/${encodeURIComponent(extId)}?key=${encodeURIComponent(rawgKey)}`,
        );
        if (!detailRes.ok) continue;
        const detail = (await detailRes.json()) as Record<string, unknown>;

        if (!hasPlayStationPlatform(detail)) continue;

        const devList = Array.isArray(detail.developers) ? detail.developers : [];
        const pubList = Array.isArray(detail.publishers) ? detail.publishers : [];
        const developer = devList.length > 0
          ? String((devList[0] as { name?: string })?.name ?? "").trim() || null
          : null;
        const publisher = pubList.length > 0
          ? String((pubList[0] as { name?: string })?.name ?? "").trim() || null
          : null;
        const summary = typeof detail.description_raw === "string"
          ? detail.description_raw.trim().slice(0, 600) || null
          : null;
        const officialUrl = typeof detail.website === "string" && detail.website.trim().length > 0
          ? detail.website.trim()
          : null;
        const released = typeof detail.released === "string" && detail.released.length > 0
          ? detail.released
          : null;

        const updatePayload: Record<string, unknown> = {
          developer,
          publisher,
          summary,
          official_url: officialUrl,
          release_date: released,
          is_tba: detail.tba === true || released === null,
          synced_at: new Date().toISOString(),
          updated_at: new Date().toISOString(),
        };

        // STRICT: Only accept RAWG's dedicated integer Metacritic critic score (0-100).
        // Never substitute RAWG's 1-5 user `rating` field.
        const rawScore = detail.metacritic;
        if (
          typeof rawScore === "number" &&
          Number.isFinite(rawScore) &&
          rawScore >= 0 &&
          rawScore <= 100
        ) {
          const score = Math.round(rawScore);
          const sourceUrl =
            typeof detail.metacritic_url === "string" && detail.metacritic_url.trim().length > 0
              ? detail.metacritic_url.trim()
              : null;

          updatePayload.actual_metascore = score;
          updatePayload.score_source = "rawg_metacritic";
          updatePayload.score_source_url = sourceUrl;
          updatePayload.score_verified_at = new Date().toISOString();
          updatePayload.prediction_status = "metascore_available";

          const { error: updErr } = await admin
            .from("upcoming_games")
            .update(updatePayload)
            .eq("id", game.id)
            .is("actual_metascore", null);

          if (!updErr) {
            updatedTitles.push(`${game.title}: ${score}`);
          }
        } else {
          await admin
            .from("upcoming_games")
            .update(updatePayload)
            .eq("id", game.id);
          metadataRefreshed++;
        }
      } catch {
        // Skip transient upstream failures for individual titles.
      }
    }

    return new Response(
      JSON.stringify({
        ok: true,
        checked: games.length,
        updated: updatedTitles.length,
        metadata_refreshed: metadataRefreshed,
        updated_titles: updatedTitles,
        source: "rawg_metacritic",
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ ok: false, error: err instanceof Error ? err.message : "Sync failed" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }
});
