# PS Tracker

**Track Your Games. Celebrate Your Journey.**

PS Tracker is a PlayStation gaming companion, personal game collection manager, trophy tracker, and independent social platform built with **Flutter**, **Riverpod**, **GoRouter**, **Supabase Free Tier**, and **GitHub Actions**.

---

## Features

- **PlayStation-Inspired Dark Design System:** Crisp contrast, electric blue & violet accents, accurate Platinum/Gold/Silver/Bronze trophy visuals, responsive mobile bottom navigation, and adaptive desktop/Web sidebar.
- **Game Library & Ratings:** Track games across 8 statuses (`Playing`, `Completed`, `Platinumed`, `Replaying`, `Backlog`, `On Hold`, `Want to Play`, `Dropped`), rate from `1.0` to `10.0` in `0.5` increments, and rank games in a drag-and-drop **S / A / B / C / D Tier List**.
- **Personal Gaming Lists:** Dedicated **Can't Wait For** (with release countdowns), **Want to Play**, **Replay List**, **Game of the Year** (by year), **Gaming Goals**, **Gaming Journal**, and **Gaming Wrapped** (with PNG recap export).
- **PlayStation Network Integration & Trophy Room:** Secure server-side NPSSO exchange via Supabase Edge Function (`psn-sync` powered by `psn-api`), clearly distinguishing `PSN Verified` data from `Manual Entry`.
- **Independent Social Platform:** Search PS Tracker players, send/accept/reject/cancel friend requests, block users, browse paginated activity feeds, receive real-time notifications, compare player stats, and compare ratings against friends & real community samples.
- **Database-Enforced Privacy:** New accounts start Public by default, with granular per-section visibility enforced at the PostgreSQL layer using **Supabase Row Level Security (RLS)**.
- **Hybrid Storage & Backup:** SQLite (`sqflite`) local cache on Android + SharedPreferences cache on Web, plus strict JSON export/import validation with duplicate detection.

---

## Downloading the Android APK & Viewing the Web Build (GitHub Actions)

Because builds run automatically on GitHub Actions:

1. Open this repository on GitHub and go to the **Actions** tab.
2. Select the latest **Android Build** workflow run.
   - Scroll to **Artifacts** and download **`ps-tracker-debug-apk`** (`app-debug.apk`).
   - Transfer to your Android device and install (enable *Install unknown apps* if prompted).
3. Select the latest **Flutter Web Build & Deploy** workflow run.
   - Download **`ps-tracker-web-build`** from Artifacts, **or** open the live **GitHub Pages** URL shown under the `deploy-pages` job once GitHub Pages is enabled in **Settings → Pages → Source: GitHub Actions**.

### Optional Release APK Signing

To build a signed release APK via **Actions → Android Build → Run workflow → Build signed release APK**:
Configure these repository **Secrets** in **Settings → Secrets and variables → Actions**:
- `ANDROID_KEYSTORE_BASE64` (base64-encoded `.jks` keystore)
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Never commit `.jks` keystores or `key.properties` to the repository.

---

## Configuring Supabase & Environment Variables

See [docs/SUPABASE_SETUP.md](docs/SUPABASE_SETUP.md) for full database migration, RLS, Storage, and Edge Function setup instructions.

In GitHub **Settings → Secrets and variables → Actions → Variables** (or Secrets), configure:
- `SUPABASE_URL` — your Supabase project URL
- `SUPABASE_ANON_KEY` — your Supabase publishable/anon key (never the `service_role` key!)
- `RAWG_API_KEY` *(optional)* — free RAWG API key for expanded Discover search

If Supabase credentials are not configured yet, PS Tracker allows entering **Local Device Mode** so you can immediately explore and persist your personal library, ratings, tier list, goals, journal, and backups locally on the device.

---

## Documentation

- [Supabase Setup & Migrations Guide](docs/SUPABASE_SETUP.md)
- [PSN Integration Architecture & Known Limitations](docs/PSN_INTEGRATION_AND_LIMITATIONS.md)
