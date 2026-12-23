// Supabase Edge Function: game-search
// Server-side proxy for free RAWG API metadata so API keys stay off the client.
// Supports `?mode=upcoming` to fetch & cache real upcoming PlayStation releases into
// `public.upcoming_games` (when SUPABASE_SERVICE_ROLE_KEY is available).
// Deploy: supabase functions deploy game-search

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const RAWG_PS_PLATFORM_IDS: Record<number, string> = {
  187: "PS5",
  18: "PS4",
  16: "PS3",
  15: "PS2",
  27: "PS1",
  19: "PS Vita",
  17: "PSP",
};

const PS_DISPLAY_ORDER = ["PS5", "PS4", "PS3", "PS2", "PS1", "PS Vita", "PSP"];

function mapPsPlatform(id: unknown, slug: unknown, name: unknown): string | null {
  const numId = typeof id === "number" ? id : Number(id);
  if (Number.isFinite(numId) && numId in RAWG_PS_PLATFORM_IDS) {
    return RAWG_PS_PLATFORM_IDS[numId];
  }

  const candidates = [slug, name]
    .filter((v): v is string => typeof v === "string" && v.trim().length > 0)
    .map((v) => v.trim().toLowerCase().replace(/[-_]+/g, " "));

  for (const norm of candidates) {
    if (norm === "playstation 5" || norm === "ps5") return "PS5";
    if (norm === "playstation 4" || norm === "ps4") return "PS4";
    if (norm === "playstation 3" || norm === "ps3") return "PS3";
    if (norm === "playstation 2" || norm === "ps2") return "PS2";
    if (
      norm === "playstation" ||
      norm === "playstation 1" ||
      norm === "ps1" ||
      norm === "psx" ||
      norm === "psone"
    ) {
      return "PS1";
    }
    if (norm === "ps vita" || norm === "psvita" || norm === "playstation vita") {
      return "PS Vita";
    }
    if (norm === "psp" || norm === "playstation portable") return "PSP";
  }

  return null;
}

// Returns strictly verified PlayStation platforms, or [] if none / unknown.
// Never defaults to ["PS5"].
function extractPsPlatforms(item: Record<string, unknown>): string[] {
  const raw = Array.isArray(item.platforms) ? item.platforms : [];
  const out = new Set<string>();
  for (const entry of raw) {
    const plat = (entry as { platform?: { id?: unknown; slug?: unknown; name?: unknown } })?.platform;
    const mapped = mapPsPlatform(plat?.id, plat?.slug, plat?.name);
    if (mapped) out.add(mapped);
  }
  return PS_DISPLAY_ORDER.filter((label) => out.has(label));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const rawgKey = Deno.env.get("RAWG_API_KEY") ?? "";
    const url = new URL(req.url);
    const mode = url.searchParams.get("mode") ?? "search";
    const query = url.searchParams.get("q") ?? "";
    const ordering = url.searchParams.get("ordering") ?? "-added";
    const pageSize = url.searchParams.get("page_size") ?? (mode === "upcoming" ? "30" : "20");
    // Strictly opt-in for resolving official GOTY nominee artwork (including
    // Nintendo/Xbox/PC nominees). Discover & Upcoming stay strictly PlayStation-only.
    const includeAllPlatforms =
      mode !== "upcoming" && url.searchParams.get("include_all_platforms") === "true";

    if (!rawgKey) {
      return new Response(
        JSON.stringify({
          results: [],
          source: "unconfigured",
          message: "RAWG_API_KEY is not set in Edge Function secrets.",
        }),
        { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    // PlayStation platforms on RAWG: 187 (PS5), 18 (PS4), 16 (PS3), 15 (PS2),
    // 27 (PS1), 19 (PS Vita), 17 (PSP).
    const rawgUrl = new URL("https://api.rawg.io/api/games");
    rawgUrl.searchParams.set("key", rawgKey);
    if (!includeAllPlatforms) {
      rawgUrl.searchParams.set("platforms", "187,18,16,15,27,19,17");
    }
    rawgUrl.searchParams.set("page_size", pageSize);
    rawgUrl.searchParams.set("ordering", ordering);

    if (mode === "upcoming") {
      const today = new Date().toISOString().split("T")[0];
      const maxDate = "2030-12-31";
      rawgUrl.searchParams.set("dates", `${today},${maxDate}`);
    }

    if (query.trim().length > 0) {
      rawgUrl.searchParams.set("search", query.trim());
    }

    const res = await fetch(rawgUrl.toString());
    const data = await res.json();
    const rawResults = Array.isArray(data.results) ? data.results : [];

    // Deduplicate by stable external ID AND strictly drop any title without a
    // verified PlayStation platform (unless explicitly opt-in for GOTY artwork).
    const seen = new Set<string>();
    const deduped = rawResults.filter((item: Record<string, unknown>) => {
      const id = String(item?.id ?? "");
      if (!id || seen.has(id)) return false;
      if (!includeAllPlatforms && extractPsPlatforms(item).length === 0) return false;
      seen.add(id);
      return true;
    });

    // In upcoming mode, upsert real releases into upcoming_games so every game has a
    // stable UUID for community Metascore predictions. Never overwrite actual_metascore.
    let cachedRows: Record<string, unknown>[] = [];
    if (mode === "upcoming" && deduped.length > 0) {
      const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
      const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
      if (supabaseUrl && serviceKey) {
        try {
          const admin = createClient(supabaseUrl, serviceKey);
          const nowIso = new Date().toISOString();
          const payload = deduped.map((item: Record<string, unknown>) => {
            const released = typeof item.released === "string" && item.released.length > 0
              ? item.released
              : null;
            const isTba = item.tba === true || released === null;
            return {
              external_source: "rawg",
              external_id: String(item.id),
              title: String(item.name ?? "Untitled"),
              cover_url: typeof item.background_image === "string" ? item.background_image : null,
              backdrop_url: typeof item.background_image === "string" ? item.background_image : null,
              release_date: released,
              is_tba: isTba,
              platforms: extractPsPlatforms(item),
              synced_at: nowIso,
              updated_at: nowIso,
            };
          });

          const { data: upserted } = await admin
            .from("upcoming_games")
            .upsert(payload, {
              onConflict: "external_source,external_id",
              ignoreDuplicates: false,
            })
            .select();

          if (Array.isArray(upserted)) {
            cachedRows = upserted;
          }
        } catch {
          // Migration 0010 may not be applied yet; still return raw RAWG results.
        }
      }
    }

    return new Response(
      JSON.stringify({
        results: deduped,
        cached_games: cachedRows,
        source: "rawg",
        mode,
      }),
      {
        status: res.status,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: err instanceof Error ? err.message : "Search failed" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }
});
