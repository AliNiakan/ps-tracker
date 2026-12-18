# Supabase Free Tier Setup Guide

PS Tracker uses **Supabase Free Tier** (Auth, PostgreSQL with Row Level Security, Storage, Realtime, and Edge Functions).

## 1. Create a Supabase Project

1. Sign in at [supabase.com](https://supabase.com) and create a new free-tier project.
2. Copy your **Project URL** (`SUPABASE_URL`) and **anon/publishable key** (`SUPABASE_ANON_KEY`) from **Project Settings → API**.
3. **Never** place the `service_role` key inside Flutter source code, `.env` commits, or GitHub client variables.

## 2. Run Database Migrations

Open **SQL Editor → New Query** in your Supabase Dashboard and paste [supabase/full_setup.sql](../supabase/full_setup.sql), then click **Run**.

*(Alternatively, execute the 4 individual files in `supabase/migrations/` in order: `0001_initial_schema.sql` → `0002_functions_and_triggers.sql` → `0003_rls_policies.sql` → `0004_storage_buckets.sql`.)*

## 3. Configure Auth Redirect URLs

In **Authentication → URL Configuration**:
- Add your GitHub Pages URL (e.g., `https://aliniakan.github.io/ps-tracker/`) to **Redirect URLs**.
- Add `io.supabase.pstracker://login-callback` for Android deep-link callbacks.

## 4. Deploy Edge Functions (Optional but Recommended)

Using the [Supabase CLI](https://supabase.com/docs/guides/cli):

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy psn-sync
supabase functions deploy game-search
```

To keep your free RAWG key off the Flutter client, set it as a Supabase Edge Function secret:

```bash
supabase secrets set RAWG_API_KEY=your_free_rawg_key
```

## 5. Configure GitHub Actions

In your GitHub repository: **Settings → Secrets and variables → Actions → Variables**, add:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

Then re-run the **Android Build** and **Flutter Web Build & Deploy** workflows.
