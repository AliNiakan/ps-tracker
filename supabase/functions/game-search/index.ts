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

function normalizePsPlatform(name: string): string {
  const lower = name.toLowerCase();
  if (lower.includes("playstation 5") || lower === "ps5") return "PS5";
  if (lower.includes("playstation 4") || lower === "ps4") return "PS4";
  if (lower.includes("playstation 3") || lower === "ps3") return "PS3";
  if (lower.includes("vita")) return "PS Vita";
  if (lower.includes("psp")) return "PSP";
  return name;
}

function extractPsPlatforms(item: Record<string, unknown>): string[] {
  const raw = Array.isArray(item.platforms) ? item.platforms : [];
  const out = new Set<string>();
  for (const entry of raw) {
    const name = String(
      (entry as { platform?: { name?: string } })?.platform?.name ?? "",
    );
    const lower = name.toLowerCase();
    if (lower.includes("playstation") || lower.startsWith("ps")) {
      out.add(normalizePsPlatform(name));
    }
  }
  return out.size > 0 ? Array.from(out) : ["PS5"];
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

    // PlayStation platforms on RAWG: 187 (PS5), 18 (PS4), 16 (PS3), 19 (PS Vita)
    const rawgUrl = new URL("https://api.rawg.io/api/games");
    rawgUrl.searchParams.set("key", rawgKey);
    rawgUrl.searchParams.set("platforms", "187,18,16,19");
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

    // Deduplicate by stable external ID
    const seen = new Set<string>();
    const deduped = rawResults.filter((item: Record<string, unknown>) => {
      const id = String(item?.id ?? "");
      if (!id || seen.has(id)) return false;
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
