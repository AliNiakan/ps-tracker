// Supabase Edge Function: sync-goty-artwork
// Resolves persistent artwork & canonical game mappings for all official
// GOTY nominees (2014+) using service_role.
//
// Priority 1: Exact/canonical match in public.games
// Priority 2: RAWG API search across all platforms (handles Nintendo/Xbox/PC nominees too)
//
// Deploy: npx supabase functions deploy sync-goty-artwork --project-ref hyvlorhcxlnhfdkgnqym

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const ROMAN_MAP: Record<string, string> = {
  viii: "8",
  vii: "7",
  vi: "6",
  iv: "4",
  iii: "3",
  ii: "2",
};

function normalizeTitle(title: string): string {
  const cleaned = title
    .toLowerCase()
    .replaceAll("ö", "o")
    .replaceAll("ō", "o")
    .replaceAll("é", "e")
    .replaceAll("’", "'")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
  return cleaned
    .split(" ")
    .filter(Boolean)
    .map((t) => ROMAN_MAP[t] ?? t)
    .join(" ");
}

interface Candidate {
  id: string;
  external_id: string | null;
  title: string;
  cover_url: string | null;
  release_date: string | null;
  provider: string;
}

function pickBestCandidate(
  nomineeTitle: string,
  nomineeYear: number,
  candidates: Candidate[],
): Candidate | null {
  const targetNorm = normalizeTitle(nomineeTitle);
  let best: Candidate | null = null;
  let bestScore = -1;

  for (const c of candidates) {
    if (!c.cover_url || c.cover_url.trim().length === 0) continue;
    const candNorm = normalizeTitle(c.title);
    if (candNorm !== targetNorm) continue;

    let score = 80;
    if (c.release_date) {
      const y = Number(String(c.release_date).slice(0, 4));
      if (Number.isFinite(y)) {
        const diff = Math.abs(y - nomineeYear);
        if (diff <= 1) score += 25;
        else if (diff <= 2) score += 10;
        else score -= 20;
      }
    }
    if (c.external_id && /^\d+$/.test(c.external_id)) score += 5;

    if (score > bestScore) {
      bestScore = score;
      best = c;
    }
  }
  return best;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const rawgKey = Deno.env.get("RAWG_API_KEY") ?? "";

  if (!supabaseUrl || !serviceKey) {
    return new Response(
      JSON.stringify({ ok: false, error: "Supabase service environment unavailable." }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }

  try {
    const admin = createClient(supabaseUrl, serviceKey);

    let limit = 25;
    if (req.method === "POST") {
      try {
        const body = await req.json();
        if (typeof body?.limit === "number" && body.limit > 0 && body.limit <= 100) {
          limit = body.limit;
        }
      } catch {
        // default limit
      }
    }

    const { data: pendingRows, error: fetchErr } = await admin
      .from("official_goty_nominees")
      .select("id, year, game_title, artwork_status, artwork_url")
      .or("artwork_status.eq.pending,artwork_url.is.null")
      .order("year", { ascending: false })
      .limit(limit);

    if (fetchErr) {
      return new Response(
        JSON.stringify({ ok: false, error: fetchErr.message }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    const nominees = Array.isArray(pendingRows) ? pendingRows : [];
    const resolved: string[] = [];
    const missing: { title: string; year: number; reason: string }[] = [];

    for (const row of nominees) {
      const title = String(row.game_title ?? "");
      const year = Number(row.year);
      let matched: Candidate | null = null;

      // Priority 1: Global public.games table
      try {
        const { data: dbGames } = await admin
          .from("games")
          .select("id, external_id, title, cover_url, release_date, source")
          .ilike("title", `%${title}%`)
          .limit(12);

        if (Array.isArray(dbGames) && dbGames.length > 0) {
          const candidates: Candidate[] = dbGames.map((g) => ({
            id: String(g.id),
            external_id: g.external_id ? String(g.external_id) : null,
            title: String(g.title ?? ""),
            cover_url: g.cover_url ? String(g.cover_url) : null,
            release_date: g.release_date ? String(g.release_date) : null,
            provider: "database",
          }));
          matched = pickBestCandidate(title, year, candidates);
        }
      } catch {
        // Fall through to RAWG
      }

      // Priority 2: RAWG search across all platforms
      if (!matched && rawgKey) {
        try {
          const searchUrl = new URL("https://api.rawg.io/api/games");
          searchUrl.searchParams.set("key", rawgKey);
          searchUrl.searchParams.set("search", title);
          searchUrl.searchParams.set("page_size", "10");
          const res = await fetch(searchUrl.toString());
          if (res.ok) {
            const data = await res.json();
            const rawResults = Array.isArray(data?.results) ? data.results : [];
            const candidates: Candidate[] = rawResults.map((item: Record<string, unknown>) => ({
              id: `rawg_${item.id}`,
              external_id: item.id != null ? String(item.id) : null,
              title: String(item.name ?? ""),
              cover_url: typeof item.background_image === "string" ? item.background_image : null,
              release_date: typeof item.released === "string" ? item.released : null,
              provider: "rawg",
            }));
            matched = pickBestCandidate(title, year, candidates);
          }
        } catch {
          // Will report missing cleanly
        }
      }

      const nowIso = new Date().toISOString();
      if (matched && matched.cover_url) {
        const updatePayload: Record<string, unknown> = {
          external_provider: matched.provider,
          external_game_id: matched.external_id,
          artwork_url: matched.cover_url,
          artwork_status: "verified",
          artwork_verified_at: nowIso,
        };
        if (matched.provider === "database") {
          updatePayload.canonical_game_id = matched.id;
        }
        await admin
          .from("official_goty_nominees")
          .update(updatePayload)
          .eq("id", row.id);
        resolved.push(`${year} ${title} (${matched.provider})`);
      } else {
        await admin
          .from("official_goty_nominees")
          .update({
            artwork_status: "missing",
            artwork_verified_at: nowIso,
          })
          .eq("id", row.id);
        missing.push({
          title,
          year,
          reason: rawgKey ? "No exact verified match with cover artwork" : "RAWG_API_KEY not configured",
        });
      }
    }

    return new Response(
      JSON.stringify({
        ok: true,
        checked: nominees.length,
        resolved_count: resolved.length,
        missing_count: missing.length,
        resolved,
        missing,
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
