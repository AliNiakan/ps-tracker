// Supabase Edge Function: game-search
// Server-side proxy for free RAWG API metadata so API keys stay off the client.
// Supports `?mode=upcoming` to fetch real upcoming PlayStation releases.
// Deploy: supabase functions deploy game-search

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const rawgKey = Deno.env.get("RAWG_API_KEY") ?? "";
    const url = new URL(req.url);
    const mode = url.searchParams.get("mode") ?? "search";
    const query = url.searchParams.get("q") ?? "";
    const ordering = url.searchParams.get("ordering") ?? (mode === "upcoming" ? "-added" : "-added");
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

    return new Response(
      JSON.stringify({
        results: deduped,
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
