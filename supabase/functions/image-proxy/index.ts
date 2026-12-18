// Supabase Edge Function: image-proxy
// Proxies game artwork from PlayStation / RAWG / Wikimedia CDNs with CORS headers for Flutter Web.
// Deploy: npx supabase functions deploy image-proxy --yes --no-verify-jwt

const ALLOWED_HOSTS = [
  "playstation.net",
  "playstation.com",
  "rawg.io",
  "wikimedia.org",
  "igdb.com",
];

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function isAllowedHost(hostname: string): boolean {
  const lower = hostname.toLowerCase();
  return ALLOWED_HOSTS.some((domain) => lower === domain || lower.endsWith(`.${domain}`));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const reqUrl = new URL(req.url);
    const targetRaw = reqUrl.searchParams.get("url");
    if (!targetRaw) {
      return new Response("Missing url query parameter", { status: 400, headers: corsHeaders });
    }

    const target = new URL(targetRaw.replace(/^http:\/\//i, "https://"));
    if (target.protocol !== "https:" || !isAllowedHost(target.hostname)) {
      return new Response("Host not allowed", { status: 403, headers: corsHeaders });
    }

    const upstream = await fetch(target.toString(), {
      headers: { "User-Agent": "PS-Tracker-ImageProxy/1.0" },
    });

    if (!upstream.ok) {
      return new Response("Upstream image unavailable", {
        status: upstream.status,
        headers: corsHeaders,
      });
    }

    const contentType = upstream.headers.get("content-type") ?? "image/jpeg";
    if (!contentType.startsWith("image/")) {
      return new Response("Non-image response rejected", { status: 415, headers: corsHeaders });
    }

    return new Response(upstream.body, {
      status: 200,
      headers: {
        ...corsHeaders,
        "Content-Type": contentType,
        "Cache-Control": "public, max-age=604800",
      },
    });
  } catch (err) {
    return new Response(err instanceof Error ? err.message : "Proxy error", {
      status: 500,
      headers: corsHeaders,
    });
  }
});
