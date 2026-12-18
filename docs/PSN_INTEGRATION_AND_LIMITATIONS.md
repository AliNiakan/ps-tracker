# PlayStation Network Integration & Known Limitations

## Architecture Overview

Sony does not offer a general public official PlayStation Network API for personal companion apps. PS Tracker integrates with PSN using the actively maintained **`psn-api`** library running inside a **Supabase Edge Function** (`supabase/functions/psn-sync/index.ts`).

### Security Principles

1. **No PSN Passwords:** PS Tracker never asks for or accepts your PlayStation password.
2. **Server-Side Token Exchange:** Users sign into `playstation.com` directly in their browser and provide a temporary `npsso` session cookie code. The `psn-sync` Edge Function exchanges this code with Sony's OAuth endpoints server-side.
3. **Zero Client Token Exposure:** Access and refresh tokens are stored strictly in `public.psn_server_credentials`, which has Row Level Security enabled with **zero** client (`anon` or `authenticated`) policies. Only the Edge Function (`service_role`) can read or refresh tokens.
4. **Verified vs. Manual Distinction:** Titles and trophies synced from Sony endpoints are marked `is_psn_verified = true` (`PSN Verified`), separating them from manually tracked entries (`Manual Entry`).

---

## Known Limitations

1. **Unofficial Sony Endpoints:** Because `psn-api` relies on unofficial PlayStation web/mobile APIs, Sony may rate-limit requests, invalidate tokens early, or change endpoint schemas without notice.
2. **PlayStation Privacy Settings:** If a player restricts their Trophy, Profile, or Play History visibility on PlayStation Network, Sony returns `403` / restricted responses. PS Tracker respects these restrictions and never fabricates missing data.
3. **Playtime Availability:** PlayStation playtime endpoints (`getUserPlayedGames`) may be unavailable or incomplete for older platforms (PS3 / PS Vita) or restricted accounts. In such cases, playtime is left unrecorded rather than estimated.
4. **PSN Friends:** PSN friend lists are separate from PS Tracker's independent Supabase social system (`App Friends`). PS Tracker does not claim to send actual PSN friend requests because no supported public Sony mechanism exists for third-party apps.
5. **Discover Game Metadata:** Live search uses the free RAWG API (via `game-search` Edge Function or optional `RAWG_API_KEY`) with a built-in curated PlayStation catalog fallback when no external key is configured.
6. **Push Notifications:** In-app notifications use Supabase Realtime (zero cost). Native mobile push notifications (FCM) are intentionally omitted from v1 to avoid extra infrastructure dependencies.
