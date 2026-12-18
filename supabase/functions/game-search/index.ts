// Supabase Edge Function: game-search
// Optional server-side proxy for free RAWG API metadata so API keys stay off the client.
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
    const query = url.searchParams.get("q") ?? "";
    const ordering = url.searchParams.get("ordering") ?? "-added";
    const pageSize = url.searchParams.get("page_size") ?? "20";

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

    // PlayStation platforms on RAWG: 187 (PS5), 18 (PS4), 16 (PS3), 19 (PS Vita), 17 (PSP), 15 (PS2), 27 (PS1)
    const rawgUrl = new URL("https://api.rawg.io/api/games");
    rawgUrl.searchParams.set("key", rawgKey);
    rawgUrl.searchParams.set("platforms", "187,18,16,19");
    rawgUrl.searchParams.set("page_size", pageSize);
    rawgUrl.searchParams.set("ordering", ordering);
    if (query.trim().length > 0) {
      rawgUrl.searchParams.set("search", query.trim());
    }

    const res = await fetch(rawgUrl.toString());
    const data = await res.json();

    return new Response(JSON.stringify({ results: data.results ?? [], source: "rawg" }), {
      status: res.status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({ error: err instanceof Error ? err.message : "Search failed" }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  }
});
